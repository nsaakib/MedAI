"""Free Web Push (VAPID) alerts that a driver has a new ambulance offer.

The push message says only that an offer is waiting. It never carries patient
details, and it is never treated as delivered: the operator sees "sent to the
push service", and the phone call to the driver stays the fallback.
"""
import base64
import json
from urllib.parse import urlsplit

from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import ec
from fastapi import Depends, HTTPException, Response
from pydantic import Field

from .core import now, token_hash
from .sos_dispatch import Strict, event

OFFER_TEXT = 'নতুন অ্যাম্বুলেন্স অফার · New ambulance offer. Med.ai খুলে গ্রহণ বা প্রত্যাখ্যান করুন।'
TEST_TEXT = 'পরীক্ষা: এই ফোনে Med.ai অ্যালার্ট চালু আছে · Test: Med.ai alerts work on this phone.'
MAX_DEVICES = 3
# Only the browsers' own push services: the server never posts to an arbitrary URL.
PUSH_HOSTS = ('fcm.googleapis.com', 'updates.push.services.mozilla.com')
PUSH_SUFFIXES = ('.push.services.mozilla.com', '.push.apple.com', '.notify.windows.com')


class PushKeys(Strict):
    p256dh: str = Field(min_length=40, max_length=200, pattern=r'^[A-Za-z0-9_=-]+$')
    auth: str = Field(min_length=16, max_length=60, pattern=r'^[A-Za-z0-9_=-]+$')


class PushSubscription(Strict):
    endpoint: str = Field(min_length=20, max_length=1000)
    keys: PushKeys
    expirationTime: int | None = None


class PushRemove(Strict):
    endpoint: str = Field(min_length=20, max_length=1000)


def allowed_endpoint(endpoint):
    try:
        url = urlsplit(endpoint)
    except ValueError:
        return False
    host = (url.hostname or '').lower()
    return (url.scheme == 'https' and not url.username and not url.password and url.port in (None, 443)
            and (host in PUSH_HOSTS or host.endswith(PUSH_SUFFIXES)))


def b64url(raw):
    return base64.urlsafe_b64encode(raw).rstrip(b'=').decode()


def vapid_keys(store):
    """The server's own VAPID key pair, created once and stored encrypted."""
    with store.db() as db:
        db.execute('BEGIN IMMEDIATE')
        row = db.execute('SELECT payload FROM sos_push_vapid WHERE id=1').fetchone()
        if row:
            return store.decrypt(row['payload'])
        key = ec.generate_private_key(ec.SECP256R1())
        pem = key.private_bytes(serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8,
                                serialization.NoEncryption()).decode()
        public = b64url(key.public_key().public_bytes(serialization.Encoding.X962,
                                                      serialization.PublicFormat.UncompressedPoint))
        keys = {'private_pem': pem, 'public': public}
        db.execute('INSERT INTO sos_push_vapid VALUES(1,?)', (store.encrypt(keys),))
        return keys


def vapid_subject():
    import os
    base = os.getenv('MEDAI_SOS_PUBLIC_BASE_URL', '').strip().rstrip('/')
    # A contact for the push services; never a personal address.
    return os.getenv('MEDAI_SOS_VAPID_SUBJECT', '').strip() or (base if base.startswith('https://') else 'mailto:dispatch@medai.invalid')


def send_push(store, subscription, message, ttl):
    """Returns 'ok', 'gone' (subscription no longer valid) or 'error'."""
    from py_vapid import Vapid
    from pywebpush import WebPushException, webpush

    keys = vapid_keys(store)
    try:
        webpush(subscription, json.dumps(message), vapid_private_key=Vapid.from_pem(keys['private_pem'].encode()),
                vapid_claims={'sub': vapid_subject()}, ttl=max(30, int(ttl)), headers={'Urgency': 'high'}, timeout=8)
        return 'ok'
    except WebPushException as error:
        code = getattr(error.response, 'status_code', None)
        return 'gone' if code in (404, 410) else 'error'
    except Exception:
        return 'error'


def offer_message(attempt):
    return {'title': 'Med.ai', 'body': OFFER_TEXT, 'url': '/sos/portal#offer=' + attempt, 'tag': 'medai-offer-' + attempt}


def devices(db, store, user_id, org_id):
    return [(r['id'], store.decrypt(r['payload'])) for r in db.execute(
        'SELECT id,payload FROM sos_push_subs WHERE user_id=? AND org_id=? ORDER BY created DESC, rowid DESC', (user_id, org_id))]


def push_once(store, send=None):
    """Send one queued offer alert. Runs in the background worker, never under the write lock while sending."""
    send = send or (lambda sub, message, ttl: send_push(store, sub, message, ttl))
    t = now()
    with store.db() as db:
        db.execute('BEGIN IMMEDIATE')
        # Offers that were accepted, withdrawn or timed out need no alert any more.
        db.execute("""UPDATE sos_push_jobs SET state='closed' WHERE state IN ('queued','sending') AND id NOT IN (
              SELECT a.id FROM sos_assignments a JOIN sos_requests r ON r.id=a.request_id
              WHERE a.active=1 AND r.status='awaiting_driver' AND r.deadline>?)""", (t,))
        row = db.execute("""SELECT j.id,j.tries,a.driver_id,a.request_id,v.org_id,r.deadline FROM sos_push_jobs j
              JOIN sos_assignments a ON a.id=j.id JOIN sos_vehicles v ON v.id=a.vehicle_id
              JOIN sos_requests r ON r.id=a.request_id
              WHERE j.state IN ('queued','sending') AND j.ready<=? ORDER BY j.ready LIMIT 1""", (t,)).fetchone()
        if not row:
            return False
        targets = devices(db, store, row['driver_id'], row['org_id'])
        if not targets:
            db.execute("UPDATE sos_push_jobs SET state='no_device' WHERE id=?", (row['id'],))
            event(db, 'worker', row['request_id'], 'push.no_device')
            return True
        db.execute("UPDATE sos_push_jobs SET state='sending',tries=tries+1,ready=? WHERE id=?", (t + 30, row['id']))
    results = [(sub_id, send(sub, offer_message(row['id']), row['deadline'] - t)) for sub_id, sub in targets]
    with store.db() as db:
        db.execute('BEGIN IMMEDIATE')
        for sub_id, result in results:
            if result == 'gone':
                db.execute('DELETE FROM sos_push_subs WHERE id=?', (sub_id,))
        if any(result == 'ok' for _, result in results):
            state = 'sent'
        elif all(result == 'gone' for _, result in results):
            state = 'no_device'
        else:
            state = 'failed' if row['tries'] + 1 >= 3 else 'queued'
        db.execute("UPDATE sos_push_jobs SET state=?,ready=? WHERE id=? AND state='sending'", (state, now() + 5, row['id']))
        if state != 'queued':
            event(db, 'worker', row['request_id'], 'push.' + state)
    return True


def register_push(app, store, auth, member):
    def fail(code, message):
        raise HTTPException(code, message)

    @app.get('/api/sos/push/key')
    def public_key():
        return {'public_key': vapid_keys(store)['public']}

    @app.get('/api/sos/driver/{org}/push')
    def push_status(org: str, user=Depends(auth)):
        with store.db() as db:
            member(db, user['id'], org, 'driver')
            count = db.execute('SELECT COUNT(*) FROM sos_push_subs WHERE user_id=? AND org_id=?', (user['id'], org)).fetchone()[0]
        return {'devices': count}

    @app.post('/api/sos/driver/{org}/push', status_code=204)
    def subscribe(org: str, body: PushSubscription, user=Depends(auth)):
        if not allowed_endpoint(body.endpoint):
            fail(422, 'This browser push service is not supported.')
        sub = {'endpoint': body.endpoint, 'keys': body.keys.model_dump()}
        with store.db() as db:
            db.execute('BEGIN IMMEDIATE')
            member(db, user['id'], org, 'driver')
            db.execute('INSERT OR REPLACE INTO sos_push_subs VALUES(?,?,?,?,?)',
                       (token_hash(body.endpoint), user['id'], org, store.encrypt(sub), now()))
            extra = db.execute('SELECT id FROM sos_push_subs WHERE user_id=? AND org_id=? ORDER BY created DESC, rowid DESC LIMIT -1 OFFSET ?',
                               (user['id'], org, MAX_DEVICES)).fetchall()
            for r in extra:
                db.execute('DELETE FROM sos_push_subs WHERE id=?', (r['id'],))
            event(db, user['id'], user['id'], 'push.subscribed')
        return Response(status_code=204)

    @app.post('/api/sos/driver/{org}/push/remove', status_code=204)
    def unsubscribe(org: str, body: PushRemove, user=Depends(auth)):
        with store.db() as db:
            db.execute('BEGIN IMMEDIATE')
            gone = db.execute('DELETE FROM sos_push_subs WHERE id=? AND user_id=?', (token_hash(body.endpoint), user['id'])).rowcount
            if gone:
                event(db, user['id'], user['id'], 'push.unsubscribed')
        return Response(status_code=204)

    @app.post('/api/sos/driver/{org}/push/test')
    def test_push(org: str, user=Depends(auth)):
        with store.db() as db:
            db.execute('BEGIN IMMEDIATE')
            member(db, user['id'], org, 'driver')
            if db.execute("SELECT 1 FROM sos_events WHERE target=? AND action='push.test' AND created>?",
                          (user['id'], now() - 20)).fetchone():
                fail(429, 'Wait a few seconds before sending another test.')
            event(db, user['id'], user['id'], 'push.test')
            targets = devices(db, store, user['id'], org)
        message = {'title': 'Med.ai', 'body': TEST_TEXT, 'url': '/sos/portal', 'tag': 'medai-test'}
        results = [(sub_id, send_push(store, sub, message, 60)) for sub_id, sub in targets]
        with store.db() as db:
            for sub_id, result in results:
                if result == 'gone':
                    db.execute('DELETE FROM sos_push_subs WHERE id=?', (sub_id,))
        return {'devices': len(targets), 'sent': sum(r == 'ok' for _, r in results)}
