from app import sos_push
from app.sos_push import push_once
from tests.test_dispatch_regression import account, client_for, partner, request

SUB = {'endpoint': 'https://fcm.googleapis.com/fcm/send/device-token-0001',
       'keys': {'p256dh': 'B' + 'x' * 86, 'auth': 'a' * 22}}


def subscribe(c, p, sub=SUB):
    return c.post(f'/api/sos/driver/{p[5]}/push', headers=p[1], json=sub)


def events(app, target):
    with app.state.store.db() as db:
        return [r[0] for r in db.execute('SELECT action FROM sos_events WHERE target=? ORDER BY id', (target,))]


def test_subscription_rules(tmp_path):
    app, c = client_for(tmp_path)
    key = c.get('/api/sos/push/key').json()['public_key']
    assert key == c.get('/api/sos/push/key').json()['public_key'] and len(key) == 87
    p = partner(c, 'push_rules')
    outsider = account(c, 'push_outsider')
    assert c.post(f'/api/sos/driver/{p[5]}/push', headers=outsider, json=SUB).status_code == 404
    # The server only ever posts to the browsers' own push services.
    for endpoint in ('https://evil.example.test/push/0001', 'http://fcm.googleapis.com/fcm/send/x0001',
                     'https://fcm.googleapis.com:8443/fcm/send/x0001'):
        assert subscribe(c, p, SUB | {'endpoint': endpoint}).status_code == 422
    assert subscribe(c, p).status_code == 204
    assert c.get(f'/api/sos/driver/{p[5]}/push', headers=p[1]).json() == {'devices': 1}
    for n in range(4):
        subscribe(c, p, SUB | {'endpoint': f'https://fcm.googleapis.com/fcm/send/other-device-{n}'})
    assert c.get(f'/api/sos/driver/{p[5]}/push', headers=p[1]).json() == {'devices': 3}
    assert c.post(f'/api/sos/driver/{p[5]}/push/remove', headers=p[1],
                  json={'endpoint': 'https://fcm.googleapis.com/fcm/send/other-device-3'}).status_code == 204
    assert c.get(f'/api/sos/driver/{p[5]}/push', headers=p[1]).json() == {'devices': 2}
    assert c.get('/sos/portal-sw.js').status_code == 200


def test_offer_push_has_no_patient_details_and_is_never_called_delivered(tmp_path):
    app, c = client_for(tmp_path)
    p = partner(c, 'push_offer')
    assert subscribe(c, p).status_code == 204
    patient = account(c, 'push_patient')
    trip = request(c, patient, 'push_trip_0000001')
    held = c.post(p[2] + '/requests/' + trip['id'] + '/assign', headers=p[0], json={}).json()
    assert held['assignment']['push'] == 'queued'
    sent = []
    assert push_once(app.state.store, send=lambda sub, message, ttl: sent.append((sub, message, ttl)) or 'ok')
    (sub, message, ttl) = sent[0]
    assert sub['endpoint'] == SUB['endpoint'] and 0 < ttl <= 90
    assert message['url'] == '/sos/portal#offer=' + held['assignment']['id']
    text = str(message)
    assert '01700000000' not in text and 'Fictional' not in text and trip['id'] not in text
    row = next(r for r in c.post(p[2] + '/board', headers=p[0]).json()['requests'] if r['id'] == trip['id'])
    assert row['assignment']['push'] == 'sent'  # sent to the push service, not "delivered"
    assert 'push.sent' in events(app, trip['id'])
    assert not push_once(app.state.store, send=lambda *a: 'ok')  # only once per offer


def test_no_device_failure_and_expired_subscription(tmp_path):
    app, c = client_for(tmp_path)
    p = partner(c, 'push_states')
    patient = account(c, 'push_states_patient')
    trip = request(c, patient, 'push_states_00001')
    c.post(p[2] + '/requests/' + trip['id'] + '/assign', headers=p[0], json={})
    assert push_once(app.state.store, send=lambda *a: 'ok')
    assert 'push.no_device' in events(app, trip['id'])
    # A phone that unsubscribed is forgotten.
    subscribe(c, p)
    with app.state.store.db() as db:
        db.execute("UPDATE sos_push_jobs SET state='queued'")
    assert push_once(app.state.store, send=lambda *a: 'gone')
    assert c.get(f'/api/sos/driver/{p[5]}/push', headers=p[1]).json() == {'devices': 0}
    # Errors are retried, then reported so the operator phones the driver.
    subscribe(c, p)
    with app.state.store.db() as db:
        db.execute("UPDATE sos_push_jobs SET state='queued',tries=0")
    for _ in range(3):
        with app.state.store.db() as db:
            db.execute('UPDATE sos_push_jobs SET ready=0')
        push_once(app.state.store, send=lambda *a: 'error')
    assert events(app, trip['id']).count('push.failed') == 1


def test_accepted_offer_is_not_pushed_and_reset_forgets_phones(tmp_path):
    app, c = client_for(tmp_path)
    p = partner(c, 'push_closed')
    subscribe(c, p)
    patient = account(c, 'push_closed_patient')
    trip = request(c, patient, 'push_closed_00001')
    held = c.post(p[2] + '/requests/' + trip['id'] + '/assign', headers=p[0], json={}).json()
    c.post(p[3] + '/' + held['assignment']['id'], headers=p[1], json={'action': 'accept'})
    assert not push_once(app.state.store, send=lambda *a: 'ok')
    with app.state.store.db() as db:
        assert db.execute('SELECT state FROM sos_push_jobs').fetchone()[0] == 'closed'
        driver = db.execute("SELECT user_id FROM sos_members WHERE org_id=? AND role='driver'", (p[5],)).fetchone()[0]
    c.post(f'/api/sos/partner/{p[5]}/drivers/{driver}/reset-password', headers=p[0])
    with app.state.store.db() as db:
        assert db.execute('SELECT COUNT(*) FROM sos_push_subs').fetchone()[0] == 0


def test_test_alert_is_rate_limited(tmp_path, monkeypatch):
    app, c = client_for(tmp_path)
    p = partner(c, 'push_test')
    subscribe(c, p)
    calls = []
    monkeypatch.setattr(sos_push, 'send_push', lambda store, sub, message, ttl: calls.append(message) or 'ok')
    assert c.post(f'/api/sos/driver/{p[5]}/push/test', headers=p[1]).json() == {'devices': 1, 'sent': 1}
    assert c.post(f'/api/sos/driver/{p[5]}/push/test', headers=p[1]).status_code == 429
    assert 'patient' not in str(calls[0]).lower()
