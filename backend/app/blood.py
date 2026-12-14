"""Blood requests between Med.ai users.

Owner's design, 2026-12-14:
- A request reaches only donors with the same blood group, in the same
  district, who opted in and have not given blood in the last 90 days.
- It needs `bags` confirmed donors plus a few backups. When both are full the
  request disappears from everyone else's app (a push removes the alert).
- A donor who cannot come withdraws: the first backup moves up, and if a place
  is open again the request goes back out to the remaining donors.
- The requester's phone is shown to the donors it was sent to; a donor's phone
  only to the requester. Names and phones are stored encrypted.
- Anyone can turn the feature off (available = 0) or leave it (DELETE).
"""
import re
from uuid import uuid4

from fastapi import Depends, HTTPException
from pydantic import Field

from . import blood_push
from .core import now
from .schemas import Strict

GROUPS = ('A+', 'A-', 'B+', 'B-', 'O+', 'O-', 'AB+', 'AB-')
DISTRICTS = (
    'Bagerhat', 'Bandarban', 'Barguna', 'Barishal', 'Bhola', 'Bogura', 'Brahmanbaria', 'Chandpur',
    'Chapai Nawabganj', 'Chattogram', 'Chuadanga', "Cox's Bazar", 'Cumilla', 'Dhaka', 'Dinajpur',
    'Faridpur', 'Feni', 'Gaibandha', 'Gazipur', 'Gopalganj', 'Habiganj', 'Jamalpur', 'Jashore',
    'Jhalokati', 'Jhenaidah', 'Joypurhat', 'Khagrachhari', 'Khulna', 'Kishoreganj', 'Kurigram',
    'Kushtia', 'Lakshmipur', 'Lalmonirhat', 'Madaripur', 'Magura', 'Manikganj', 'Meherpur',
    'Moulvibazar', 'Munshiganj', 'Mymensingh', 'Naogaon', 'Narail', 'Narayanganj', 'Narsingdi',
    'Natore', 'Netrokona', 'Nilphamari', 'Noakhali', 'Pabna', 'Panchagarh', 'Patuakhali',
    'Pirojpur', 'Rajbari', 'Rajshahi', 'Rangamati', 'Rangpur', 'Satkhira', 'Shariatpur', 'Sherpur',
    'Sirajganj', 'Sunamganj', 'Sylhet', 'Tangail', 'Thakurgaon',
)
REST_DAYS = 90            # no alerts for this long after giving blood
OPEN_LIMIT = 2            # open requests per account at a time
DAILY_LIMIT = 4           # new requests per account per 24 hours
GRACE = 24 * 3600         # a request closes itself this long after it was needed
MAX_DEVICES = 3
PHONE = r'^\+?[0-9][0-9 -]{5,22}$'
SCHEMA = (
    'CREATE TABLE IF NOT EXISTS blood_donors(user_id TEXT PRIMARY KEY REFERENCES users(id),blood_group TEXT NOT NULL,'
    'district TEXT NOT NULL,available INTEGER NOT NULL,last_donated INTEGER,payload BLOB NOT NULL,updated INTEGER NOT NULL)',
    'CREATE INDEX IF NOT EXISTS blood_donor_match ON blood_donors(blood_group,district,available)',
    'CREATE TABLE IF NOT EXISTS blood_devices(token TEXT PRIMARY KEY,user_id TEXT NOT NULL REFERENCES users(id),updated INTEGER NOT NULL)',
    'CREATE TABLE IF NOT EXISTS blood_requests(id TEXT PRIMARY KEY,user_id TEXT NOT NULL REFERENCES users(id),'
    'blood_group TEXT NOT NULL,district TEXT NOT NULL,bags INTEGER NOT NULL,needed_by INTEGER NOT NULL,'
    'status TEXT NOT NULL,payload BLOB NOT NULL,created INTEGER NOT NULL,updated INTEGER NOT NULL)',
    'CREATE INDEX IF NOT EXISTS blood_request_match ON blood_requests(blood_group,district,status)',
    'CREATE TABLE IF NOT EXISTS blood_responses(request_id TEXT NOT NULL,user_id TEXT NOT NULL,role TEXT NOT NULL,'
    'created INTEGER NOT NULL,PRIMARY KEY(request_id,user_id))',
    'CREATE TABLE IF NOT EXISTS blood_notified(request_id TEXT NOT NULL,user_id TEXT NOT NULL,PRIMARY KEY(request_id,user_id))',
    'CREATE TABLE IF NOT EXISTS blood_reports(request_id TEXT NOT NULL,user_id TEXT NOT NULL,reason TEXT NOT NULL,'
    'created INTEGER NOT NULL,PRIMARY KEY(request_id,user_id))',
)


def backups_for(bags):
    """Backups wanted besides the confirmed donors: 2 for one bag, else 3."""
    return 2 if bags == 1 else 3


class Donor(Strict):
    blood_group: str = Field(pattern=r'^(A|B|O|AB)[+-]$')
    district: str = Field(min_length=2, max_length=40)
    available: bool = True
    last_donated: str | None = Field(default=None, pattern=r'^\d{4}-\d{2}-\d{2}$')
    name: str = Field(min_length=1, max_length=80)
    phone: str = Field(pattern=PHONE)


class Device(Strict):
    token: str = Field(min_length=20, max_length=4096)


class NewRequest(Strict):
    blood_group: str = Field(pattern=r'^(A|B|O|AB)[+-]$')
    district: str = Field(min_length=2, max_length=40)
    bags: int = Field(ge=1, le=10)
    hospital: str = Field(min_length=2, max_length=160)
    lat: float | None = Field(default=None, ge=20, le=27.5)     # Bangladesh
    lng: float | None = Field(default=None, ge=87.5, le=93)
    needed_by: int = Field(gt=0)
    name: str = Field(min_length=1, max_length=80)
    phone: str = Field(pattern=PHONE)
    note: str = Field(default='', max_length=300)


class Respond(Strict):
    role: str = Field(default='donor', pattern=r'^(donor|backup)$')


class Report(Strict):
    reason: str = Field(min_length=2, max_length=300)


def _date_epoch(value):
    if not value:
        return None
    y, m, d = (int(x) for x in value.split('-'))
    import calendar
    return calendar.timegm((y, m, d, 0, 0, 0))


def _epoch_date(value):
    if value is None:
        return None
    import time
    return time.strftime('%Y-%m-%d', time.gmtime(value))


def register_blood(app, store, auth):
    with store.db() as db:
        for statement in SCHEMA:
            db.execute(statement)

    def district(value):
        if value not in DISTRICTS:
            raise HTTPException(422, 'Choose a district from the list.')
        return value

    def live(db):
        """Close requests whose time has passed (lazily, on every read)."""
        db.execute("UPDATE blood_requests SET status='expired',updated=? WHERE status IN ('open','full') AND needed_by<?",
                   (now(), now() - GRACE))

    def donor(db, uid):
        return db.execute('SELECT * FROM blood_donors WHERE user_id=?', (uid,)).fetchone()

    def eligible(db, req, exclude=()):
        """Donors this request should reach right now."""
        rest = now() - REST_DAYS * 86400
        rows = db.execute(
            'SELECT user_id FROM blood_donors WHERE blood_group=? AND district=? AND available=1 '
            'AND (last_donated IS NULL OR last_donated<?) AND user_id<>?',
            (req['blood_group'], req['district'], rest, req['user_id'])).fetchall()
        responded = {r['user_id'] for r in db.execute(
            'SELECT user_id FROM blood_responses WHERE request_id=?', (req['id'],))}
        return [r['user_id'] for r in rows if r['user_id'] not in responded and r['user_id'] not in exclude]

    def tokens(db, uids):
        if not uids:
            return []
        marks = ','.join('?' * len(uids))
        return [r['token'] for r in db.execute(f'SELECT token FROM blood_devices WHERE user_id IN ({marks})', list(uids))]

    def counts(db, rid):
        rows = db.execute('SELECT role,COUNT(*) n FROM blood_responses WHERE request_id=? GROUP BY role', (rid,)).fetchall()
        got = {r['role']: r['n'] for r in rows}
        return got.get('donor', 0), got.get('backup', 0)

    def refresh_status(db, req):
        """open ↔ full from the current responses. Returns the new status."""
        if req['status'] not in ('open', 'full'):
            return req['status']
        donors, backups = counts(db, req['id'])
        status = 'full' if donors >= req['bags'] and backups >= backups_for(req['bags']) else 'open'
        if status != req['status']:
            db.execute('UPDATE blood_requests SET status=?,updated=? WHERE id=?', (status, now(), req['id']))
        return status

    def alert(db, req, uids, action):
        """Send (or withdraw) the request alert on these donors' phones."""
        if action == 'new':
            for uid in uids:
                db.execute('INSERT OR IGNORE INTO blood_notified VALUES(?,?)', (req['id'], uid))
        blood_push.send(tokens(db, uids), action, req['id'], req['blood_group'], req['bags'],
                        store.decrypt(req['payload']).get('hospital', ''), on_invalid=forget)

    def forget(token):
        with store.db() as db:
            db.execute('DELETE FROM blood_devices WHERE token=?', (token,))

    def notified_waiting(db, rid):
        """Notified donors who have not answered: their alert is removed when full."""
        return [r['user_id'] for r in db.execute(
            'SELECT n.user_id FROM blood_notified n LEFT JOIN blood_responses r '
            'ON r.request_id=n.request_id AND r.user_id=n.user_id WHERE n.request_id=? AND r.user_id IS NULL', (rid,))]

    def view(db, req, uid):
        """What this account may see of one request."""
        data = store.decrypt(req['payload'])
        donors, backups = counts(db, req['id'])
        mine = req['user_id'] == uid
        me = db.execute('SELECT role FROM blood_responses WHERE request_id=? AND user_id=?', (req['id'], uid)).fetchone()
        out = dict(id=req['id'], blood_group=req['blood_group'], district=req['district'], bags=req['bags'],
                   backups_wanted=backups_for(req['bags']), donors=donors, backups=backups,
                   needed_by=req['needed_by'], status=req['status'], created=req['created'],
                   hospital=data['hospital'], lat=data.get('lat'), lng=data.get('lng'), note=data.get('note', ''),
                   requester=dict(name=data['name'], phone=data['phone']), mine=mine,
                   my_role=me['role'] if me else None)
        if mine:
            people = []
            for r in db.execute('SELECT user_id,role,created FROM blood_responses WHERE request_id=? ORDER BY created,rowid',
                                (req['id'],)):
                d = donor(db, r['user_id'])
                info = store.decrypt(d['payload']) if d else {}
                people.append(dict(role=r['role'], name=info.get('name', ''), phone=info.get('phone', ''),
                                   since=r['created']))
            out['responders'] = people
        return out

    def readable(db, req, uid):
        """Requester, responders, and the donors it can reach may open a request."""
        if req['user_id'] == uid:
            return True
        if db.execute('SELECT 1 FROM blood_responses WHERE request_id=? AND user_id=?', (req['id'], uid)).fetchone():
            return True
        if req['status'] != 'open':
            return False
        d = donor(db, uid)
        return bool(d and d['blood_group'] == req['blood_group'] and d['district'] == req['district'])

    def load(db, rid, uid):
        live(db)
        req = db.execute('SELECT * FROM blood_requests WHERE id=?', (rid,)).fetchone()
        if not req or not readable(db, req, uid):
            raise HTTPException(404, 'This request is closed or not available.')
        return req

    @app.get('/api/blood/options')
    def options():
        return {'groups': GROUPS, 'districts': DISTRICTS, 'rest_days': REST_DAYS, 'push': blood_push.enabled()}

    @app.get('/api/blood/me')
    def me(user=Depends(auth)):
        with store.db() as db:
            d = donor(db, user['id'])
        if not d:
            return {'donor': None}
        info = store.decrypt(d['payload'])
        rested = d['last_donated'] is None or d['last_donated'] < now() - REST_DAYS * 86400
        return {'donor': dict(blood_group=d['blood_group'], district=d['district'], available=bool(d['available']),
                              last_donated=_epoch_date(d['last_donated']), name=info['name'], phone=info['phone'],
                              resting=not rested)}

    @app.put('/api/blood/me')
    def save_me(body: Donor, user=Depends(auth)):
        district(body.district)
        if body.blood_group not in GROUPS:
            raise HTTPException(422, 'Unknown blood group.')
        last = _date_epoch(body.last_donated)
        if last and last > now() + 86400:
            raise HTTPException(422, 'The last donation date cannot be in the future.')
        with store.db() as db:
            db.execute('INSERT INTO blood_donors VALUES(?,?,?,?,?,?,?) ON CONFLICT(user_id) DO UPDATE SET '
                       'blood_group=excluded.blood_group,district=excluded.district,available=excluded.available,'
                       'last_donated=excluded.last_donated,payload=excluded.payload,updated=excluded.updated',
                       (user['id'], body.blood_group, body.district, int(body.available), last,
                        store.encrypt({'name': body.name, 'phone': body.phone}), now()))
            store.audit(db, user['id'], 'blood.donor_saved', user['id'])
        return me(user)

    @app.delete('/api/blood/me')
    def leave(user=Depends(auth)):
        with store.db() as db:
            # Leaving also frees any place this donor held.
            for r in db.execute('SELECT request_id FROM blood_responses WHERE user_id=?', (user['id'],)).fetchall():
                withdraw_from(db, r['request_id'], user['id'])
            db.execute('DELETE FROM blood_donors WHERE user_id=?', (user['id'],))
            db.execute('DELETE FROM blood_devices WHERE user_id=?', (user['id'],))
            store.audit(db, user['id'], 'blood.donor_left', user['id'])
        return {'donor': None}

    @app.post('/api/blood/device')
    def device(body: Device, user=Depends(auth)):
        with store.db() as db:
            db.execute('INSERT INTO blood_devices VALUES(?,?,?) ON CONFLICT(token) DO UPDATE SET '
                       'user_id=excluded.user_id,updated=excluded.updated', (body.token, user['id'], now()))
            extra = db.execute('SELECT token FROM blood_devices WHERE user_id=? ORDER BY updated DESC LIMIT -1 OFFSET ?',
                               (user['id'], MAX_DEVICES)).fetchall()
            for r in extra:
                db.execute('DELETE FROM blood_devices WHERE token=?', (r['token'],))
        return {'ok': True}

    @app.get('/api/blood/feed')
    def feed(user=Depends(auth)):
        uid = user['id']
        with store.db() as db:
            live(db)
            d = donor(db, uid)
            matching = []
            resting = bool(d and d['last_donated'] and d['last_donated'] >= now() - REST_DAYS * 86400)
            if d and d['available'] and not resting:
                for req in db.execute("SELECT * FROM blood_requests WHERE blood_group=? AND district=? AND status='open' "
                                      'AND user_id<>? ORDER BY needed_by', (d['blood_group'], d['district'], uid)).fetchall():
                    matching.append(view(db, req, uid))
            answered = [view(db, req, uid) for req in db.execute(
                "SELECT q.* FROM blood_requests q JOIN blood_responses r ON r.request_id=q.id WHERE r.user_id=? "
                "AND q.status IN ('open','full') ORDER BY q.needed_by", (uid,)).fetchall()]
            mine = [view(db, req, uid) for req in db.execute(
                'SELECT * FROM blood_requests WHERE user_id=? ORDER BY created DESC LIMIT 20', (uid,)).fetchall()]
        answered_ids = {r['id'] for r in answered}
        return {'matching': [r for r in matching if r['id'] not in answered_ids], 'answered': answered, 'mine': mine}

    @app.post('/api/blood/requests')
    def create(body: NewRequest, user=Depends(auth)):
        uid = user['id']
        district(body.district)
        if body.needed_by < now() - 3600 or body.needed_by > now() + 30 * 86400:
            raise HTTPException(422, 'Choose when the blood is needed: from now up to 30 days ahead.')
        with store.db() as db:
            live(db)
            if db.execute("SELECT COUNT(*) FROM blood_requests WHERE user_id=? AND status IN ('open','full')",
                          (uid,)).fetchone()[0] >= OPEN_LIMIT:
                raise HTTPException(429, 'You already have two open requests. Close one first.')
            if db.execute('SELECT COUNT(*) FROM blood_requests WHERE user_id=? AND created>?',
                          (uid, now() - 86400)).fetchone()[0] >= DAILY_LIMIT:
                raise HTTPException(429, 'Too many requests today. Try again tomorrow.')
            rid = uuid4().hex
            payload = dict(hospital=body.hospital, lat=body.lat, lng=body.lng, name=body.name,
                           phone=body.phone, note=re.sub(r'\s+', ' ', body.note))
            db.execute('INSERT INTO blood_requests VALUES(?,?,?,?,?,?,?,?,?,?)',
                       (rid, uid, body.blood_group, body.district, body.bags, body.needed_by, 'open',
                        store.encrypt(payload), now(), now()))
            req = db.execute('SELECT * FROM blood_requests WHERE id=?', (rid,)).fetchone()
            reached = eligible(db, req)
            alert(db, req, reached, 'new')
            store.audit(db, uid, 'blood.request_created', rid)
            result = view(db, req, uid)
        result['reached'] = len(reached)
        return result

    @app.get('/api/blood/requests/{rid}')
    def detail(rid: str, user=Depends(auth)):
        with store.db() as db:
            return view(db, load(db, rid, user['id']), user['id'])

    @app.post('/api/blood/requests/{rid}/respond')
    def respond(rid: str, body: Respond, user=Depends(auth)):
        uid = user['id']
        with store.db() as db:
            req = load(db, rid, uid)
            if req['user_id'] == uid:
                raise HTTPException(422, 'This is your own request.')
            if req['status'] not in ('open', 'full'):
                raise HTTPException(409, 'This request is closed.')
            d = donor(db, uid)
            if not d or d['blood_group'] != req['blood_group']:
                raise HTTPException(403, 'Only donors with this blood group can answer.')
            if d['last_donated'] and d['last_donated'] >= now() - REST_DAYS * 86400:
                raise HTTPException(403, 'You gave blood less than 3 months ago. Please rest a little longer.')
            if db.execute('SELECT 1 FROM blood_responses WHERE request_id=? AND user_id=?', (rid, uid)).fetchone():
                return view(db, req, uid)
            donors, backups = counts(db, rid)
            if body.role == 'donor' and donors < req['bags']:
                role = 'donor'
            elif backups < backups_for(req['bags']):
                role = 'backup'
            elif donors < req['bags']:
                role = 'donor'
            else:
                raise HTTPException(409, 'Enough donors have already answered. Thank you!')
            db.execute('INSERT INTO blood_responses VALUES(?,?,?,?)', (rid, uid, role, now()))
            db.execute('INSERT OR IGNORE INTO blood_notified VALUES(?,?)', (rid, uid))
            was = req['status']
            if refresh_status(db, req) == 'full' and was == 'open':
                # Full: take the alert off everyone who has not answered.
                alert(db, req, notified_waiting(db, rid), 'close')
            blood_push.send(tokens(db, [req['user_id']]), 'answered', rid, req['blood_group'], req['bags'], '',
                            on_invalid=forget)
            store.audit(db, uid, f'blood.{role}', rid)
            return view(db, db.execute('SELECT * FROM blood_requests WHERE id=?', (rid,)).fetchone(), uid)

    def withdraw_from(db, rid, uid):
        row = db.execute('SELECT role FROM blood_responses WHERE request_id=? AND user_id=?', (rid, uid)).fetchone()
        if not row:
            return
        req = db.execute('SELECT * FROM blood_requests WHERE id=?', (rid,)).fetchone()
        db.execute('DELETE FROM blood_responses WHERE request_id=? AND user_id=?', (rid, uid))
        if not req or req['status'] not in ('open', 'full'):
            return
        if row['role'] == 'donor':
            first = db.execute("SELECT user_id FROM blood_responses WHERE request_id=? AND role='backup' "
                               'ORDER BY created,rowid LIMIT 1', (rid,)).fetchone()
            if first:
                db.execute("UPDATE blood_responses SET role='donor' WHERE request_id=? AND user_id=?",
                           (rid, first['user_id']))
                blood_push.send(tokens(db, [first['user_id']]), 'promoted', rid, req['blood_group'], req['bags'],
                                store.decrypt(req['payload']).get('hospital', ''), on_invalid=forget)
        was = req['status']
        if refresh_status(db, req) == 'open' and was == 'full':
            # A place opened again: send the request back out, except to the one who left.
            alert(db, req, eligible(db, req, exclude={uid}), 'new')
        blood_push.send(tokens(db, [req['user_id']]), 'withdrawn', rid, req['blood_group'], req['bags'], '',
                        on_invalid=forget)

    @app.delete('/api/blood/requests/{rid}/respond')
    def withdraw(rid: str, user=Depends(auth)):
        uid = user['id']
        with store.db() as db:
            req = load(db, rid, uid)
            withdraw_from(db, rid, uid)
            store.audit(db, uid, 'blood.withdrawn', rid)
            return view(db, db.execute('SELECT * FROM blood_requests WHERE id=?', (req['id'],)).fetchone(), uid)

    @app.post('/api/blood/requests/{rid}/close')
    def close(rid: str, user=Depends(auth)):
        uid = user['id']
        with store.db() as db:
            req = load(db, rid, uid)
            if req['user_id'] != uid:
                raise HTTPException(403, 'Only the person who asked can close this request.')
            if req['status'] in ('open', 'full'):
                db.execute("UPDATE blood_requests SET status='closed',updated=? WHERE id=?", (now(), rid))
                everyone = [r['user_id'] for r in db.execute('SELECT user_id FROM blood_notified WHERE request_id=?', (rid,))]
                alert(db, req, everyone, 'close')
                store.audit(db, uid, 'blood.request_closed', rid)
            return view(db, db.execute('SELECT * FROM blood_requests WHERE id=?', (rid,)).fetchone(), uid)

    @app.post('/api/blood/requests/{rid}/report')
    def report(rid: str, body: Report, user=Depends(auth)):
        with store.db() as db:
            load(db, rid, user['id'])
            db.execute('INSERT OR REPLACE INTO blood_reports VALUES(?,?,?,?)', (rid, user['id'], body.reason, now()))
            store.audit(db, user['id'], 'blood.reported', rid)
        return {'ok': True}
