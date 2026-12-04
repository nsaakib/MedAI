"""Partner self-service for a verified organization: profile, drivers and ambulances.

Only operators of a Med.ai-verified organization can use these endpoints. The owner
decided (2026-12-03) that vehicles and drivers added here can take emergencies
straight away, so every change is written to the audit log with the operator's id.
"""
import re
import secrets
from typing import Literal

from fastapi import Depends, HTTPException
from pydantic import Field

from .core import now, uid, token_hash, password_hash, verify_password
from .sos_dispatch import ACTIVE, EQUIPMENT, PHONE, Point, Strict, event

DRIVER_DOMAIN = 'driver.medai.local'
SANDBOX_PHONE = re.compile(r'^0170000000[0-9]$')
CATEGORY = Literal['basic', 'advanced', 'neonatal']
STATUS = Literal['available', 'offline', 'out_of_service']
# Easy to read aloud and copy by hand: no 0/O or 1/l/I.
ALPHABET = 'abcdefghjkmnpqrstuvwxyz23456789'


class Profile(Point):
    name: str = Field(min_length=2, max_length=120, pattern=r'\S')
    address: str = Field(min_length=4, max_length=220, pattern=r'\S')
    phone: str = Field(max_length=20)


class NewDriver(Strict):
    name: str = Field(min_length=2, max_length=120, pattern=r'\S')
    phone: str = Field(max_length=20)


class VehicleIn(Strict):
    registration: str = Field(min_length=3, max_length=45, pattern=r'\S')
    category: CATEGORY
    equipment: list[str] = Field(default_factory=list, max_length=5)
    driver_id: str = Field(min_length=1, max_length=80)
    notes: str = Field(default='', max_length=250)


class PasswordChange(Strict):
    current: str = Field(min_length=1, max_length=256)
    new: str = Field(min_length=10, max_length=256)


def normal_phone(value):
    phone = re.sub(r'[\s-]', '', value)
    if phone.startswith('+88'):
        phone = phone[3:]
    elif phone.startswith('88'):
        phone = phone[2:]
    return phone


def driver_login(phone):
    """Drivers sign in with their mobile number; logins need an email-shaped id."""
    return f'{phone}@{DRIVER_DOMAIN}'


def one_time_password():
    raw = ''.join(secrets.choice(ALPHABET) for _ in range(12))
    return '-'.join(raw[i:i + 4] for i in range(0, 12, 4))


def plate_hash(registration):
    return token_hash(re.sub(r'[\s-]', '', registration.casefold()))


def register_partner_fleet(app, store, auth):
    sandbox = app.state.sos_sandbox

    def fail(code, message):
        raise HTTPException(code, message)

    def operator(db, user, org):
        if not db.execute("""SELECT 1 FROM sos_members m JOIN sos_orgs o ON m.org_id=o.id
                WHERE m.user_id=? AND m.org_id=? AND m.role='operator' AND m.verified=1 AND o.verified=1""",
                          (user['id'], org)).fetchone():
            fail(404, 'No authorized dispatch record')

    def check_phone(phone, driver=False):
        if sandbox:
            if not SANDBOX_PHONE.fullmatch(phone):
                fail(422, 'Use a test number from 01700000000 to 01700000009 in the sandbox.'
                     if driver else 'Use the test number 01700000000 in the sandbox.')
        elif not PHONE.fullmatch(phone):
            fail(422, 'Enter a valid Bangladesh mobile number.')

    def busy(db, org, driver=None, vehicle=None):
        sql = f"""SELECT 1 FROM sos_assignments a JOIN sos_requests r ON r.id=a.request_id
                  WHERE a.active=1 AND r.org_id=? AND r.status IN {ACTIVE}"""
        args = [org]
        if driver:
            sql += ' AND a.driver_id=?'
            args.append(driver)
        if vehicle:
            sql += ' AND a.vehicle_id=?'
            args.append(vehicle)
        return db.execute(sql, args).fetchone() is not None

    def driver_row(db, org, driver_id):
        row = db.execute("""SELECT * FROM sos_members WHERE org_id=? AND user_id=? AND role='driver'""",
                         (org, driver_id)).fetchone()
        if not row:
            fail(404, 'Driver not found in this organization.')
        return row

    def vehicle_out(db, row):
        data = store.decrypt(row['payload'])
        driver = db.execute("SELECT payload,verified FROM sos_members WHERE org_id=? AND user_id=? AND role='driver'",
                            (row['org_id'], row['driver_id'])).fetchone()
        return {'id': row['id'], 'status': row['status'], 'driver_id': row['driver_id'],
                'driver': store.decrypt(driver['payload']) if driver else None,
                'driver_active': bool(driver and driver['verified']),
                'registration': data.get('registration'), 'category': data.get('category'),
                'equipment': data.get('equipment', []), 'notes': data.get('notes', '')}

    def check_vehicle(db, org, body, vehicle_id=None):
        if not set(body.equipment) <= EQUIPMENT:
            fail(422, 'Unknown equipment: use ' + ', '.join(sorted(EQUIPMENT)))
        if not db.execute("SELECT 1 FROM sos_members WHERE org_id=? AND user_id=? AND role='driver' AND verified=1",
                          (org, body.driver_id)).fetchone():
            fail(422, 'Choose an active driver from this organization.')
        other = db.execute('SELECT id FROM sos_vehicles WHERE driver_id=?', (body.driver_id,)).fetchone()
        if other and other['id'] != vehicle_id:
            fail(409, 'This driver already drives ' + other['id'] + '. Change that ambulance first.')
        same = db.execute('SELECT id FROM sos_vehicles WHERE registration_hash=?',
                          (plate_hash(body.registration),)).fetchone()
        if same and same['id'] != vehicle_id:
            fail(409, 'An ambulance with this registration number is already enrolled.')

    @app.get('/api/sos/partner/{org}/profile')
    def profile(org: str, user=Depends(auth)):
        with store.db() as db:
            operator(db, user, org)
            row = db.execute('SELECT * FROM sos_orgs WHERE id=?', (org,)).fetchone()
            data = store.decrypt(row['payload'])
            me = db.execute("SELECT payload FROM sos_members WHERE org_id=? AND user_id=? AND role='operator'",
                            (org, user['id'])).fetchone()
            counts = {
                'drivers': db.execute("SELECT COUNT(*) FROM sos_members WHERE org_id=? AND role='driver' AND verified=1",
                                      (org,)).fetchone()[0],
                'vehicles': db.execute('SELECT COUNT(*) FROM sos_vehicles WHERE org_id=?', (org,)).fetchone()[0],
            }
            return {'id': org, 'verified': bool(row['verified']), 'sandbox': sandbox, **data,
                    'operator': store.decrypt(me['payload']), 'counts': counts}

    @app.put('/api/sos/partner/{org}/profile')
    def update_profile(org: str, body: Profile, user=Depends(auth)):
        phone = normal_phone(body.phone)
        check_phone(phone)
        with store.db() as db:
            db.execute('BEGIN IMMEDIATE')
            operator(db, user, org)
            row = db.execute('SELECT payload FROM sos_orgs WHERE id=?', (org,)).fetchone()
            data = store.decrypt(row['payload'])
            name = body.name.strip()
            if sandbox and not name.startswith('TEST · '):
                name = 'TEST · ' + name
            data.update(name=name, address=body.address.strip(), lat=body.lat, lng=body.lng,
                        phone='' if sandbox else phone)
            db.execute('UPDATE sos_orgs SET payload=? WHERE id=?', (store.encrypt(data), org))
            event(db, user['id'], org, 'org.profile_updated')
        return profile(org, user)

    @app.get('/api/sos/partner/{org}/drivers')
    def drivers(org: str, user=Depends(auth)):
        with store.db() as db:
            operator(db, user, org)
            rows = db.execute("""SELECT m.user_id,m.verified,m.last_seen,m.payload,v.id AS vehicle_id,
                    (SELECT 1 FROM sos_must_change c WHERE c.user_id=m.user_id) AS must_change
                FROM sos_members m LEFT JOIN sos_vehicles v ON v.driver_id=m.user_id AND v.org_id=m.org_id
                WHERE m.org_id=? AND m.role='driver' ORDER BY m.verified DESC""", (org,)).fetchall()
            result = []
            for r in rows:
                data = store.decrypt(r['payload'])
                result.append({'id': r['user_id'], 'name': data.get('name'), 'phone': data.get('phone'),
                               'active': bool(r['verified']), 'vehicle_id': r['vehicle_id'],
                               'password_pending': bool(r['must_change']),
                               'login': data.get('phone') or None})
            return result

    @app.post('/api/sos/partner/{org}/drivers', status_code=201)
    def add_driver(org: str, body: NewDriver, user=Depends(auth)):
        phone = normal_phone(body.phone)
        check_phone(phone, driver=True)
        password = one_time_password()
        encoded = password_hash(password)
        with store.db() as db:
            db.execute('BEGIN IMMEDIATE')
            operator(db, user, org)
            login = driver_login(phone)
            if db.execute('SELECT 1 FROM users WHERE email_hash=?', (token_hash(login),)).fetchone():
                fail(409, 'This mobile number already has a driver login. Reset its password instead.')
            driver_id = uid()
            db.execute('INSERT INTO users VALUES(?,?,?,?,?)', (driver_id, token_hash(login), encoded, 'patient', now()))
            db.execute('INSERT INTO states VALUES(?,?,?)',
                       (driver_id, 0, store.encrypt(dict(name=body.name.strip(), email=login, phone=phone))))
            db.execute('INSERT INTO sos_members VALUES(?,?,?,?,?,?)',
                       (driver_id, org, 'driver', 1, 0, store.encrypt(dict(name=body.name.strip(), phone=phone))))
            db.execute('INSERT INTO sos_must_change VALUES(?,?)', (driver_id, now()))
            event(db, user['id'], driver_id, 'driver.added')
        # The password is shown once and never stored in readable form.
        return {'id': driver_id, 'login': phone, 'password': password}

    @app.post('/api/sos/partner/{org}/drivers/{driver_id}/reset-password')
    def reset_driver(org: str, driver_id: str, user=Depends(auth)):
        password = one_time_password()
        encoded = password_hash(password)
        with store.db() as db:
            db.execute('BEGIN IMMEDIATE')
            operator(db, user, org)
            row = driver_row(db, org, driver_id)
            if not row['verified']:
                fail(409, 'Reactivate the driver first.')
            db.execute('UPDATE users SET password=? WHERE id=?', (encoded, driver_id))
            db.execute('DELETE FROM sessions WHERE user_id=?', (driver_id,))
            db.execute('DELETE FROM sos_push_subs WHERE user_id=?', (driver_id,))
            db.execute('INSERT OR REPLACE INTO sos_must_change VALUES(?,?)', (driver_id, now()))
            event(db, user['id'], driver_id, 'driver.password_reset')
            phone = store.decrypt(row['payload']).get('phone')
        return {'id': driver_id, 'login': phone, 'password': password}

    @app.post('/api/sos/partner/{org}/drivers/{driver_id}/active')
    def driver_active(org: str, driver_id: str, active: bool, user=Depends(auth)):
        with store.db() as db:
            db.execute('BEGIN IMMEDIATE')
            operator(db, user, org)
            driver_row(db, org, driver_id)
            if not active:
                if busy(db, org, driver=driver_id):
                    fail(409, 'This driver has an active trip. Finish or reassign it first.')
                db.execute("UPDATE sos_vehicles SET status='offline' WHERE org_id=? AND driver_id=?", (org, driver_id))
                db.execute('DELETE FROM sessions WHERE user_id=?', (driver_id,))
                db.execute('DELETE FROM sos_push_subs WHERE user_id=?', (driver_id,))
            db.execute("UPDATE sos_members SET verified=?,last_seen=0 WHERE org_id=? AND user_id=? AND role='driver'",
                       (int(active), org, driver_id))
            event(db, user['id'], driver_id, 'driver.' + ('reactivated' if active else 'deactivated'))
        return {'id': driver_id, 'active': active}

    @app.get('/api/sos/partner/{org}/vehicles')
    def vehicles(org: str, user=Depends(auth)):
        with store.db() as db:
            operator(db, user, org)
            return [vehicle_out(db, r) for r in
                    db.execute('SELECT * FROM sos_vehicles WHERE org_id=? ORDER BY id', (org,)).fetchall()]

    @app.post('/api/sos/partner/{org}/vehicles', status_code=201)
    def add_vehicle(org: str, body: VehicleIn, user=Depends(auth)):
        with store.db() as db:
            db.execute('BEGIN IMMEDIATE')
            operator(db, user, org)
            check_vehicle(db, org, body)
            vehicle_id = ('TEST-' if sandbox else 'AMB-') + uid()[:8].upper()
            # New ambulances start offline; the operator or driver marks them available.
            db.execute('INSERT INTO sos_vehicles VALUES(?,?,?,?,?,?)',
                       (vehicle_id, org, body.driver_id, 'offline', plate_hash(body.registration),
                        store.encrypt(dict(registration=body.registration.strip(), category=body.category,
                                           equipment=sorted(set(body.equipment)), notes=body.notes.strip()))))
            event(db, user['id'], vehicle_id, 'vehicle.added')
            return vehicle_out(db, db.execute('SELECT * FROM sos_vehicles WHERE id=?', (vehicle_id,)).fetchone())

    @app.put('/api/sos/partner/{org}/vehicles/{vehicle_id}')
    def edit_vehicle(org: str, vehicle_id: str, body: VehicleIn, user=Depends(auth)):
        with store.db() as db:
            db.execute('BEGIN IMMEDIATE')
            operator(db, user, org)
            row = db.execute('SELECT * FROM sos_vehicles WHERE id=? AND org_id=?', (vehicle_id, org)).fetchone()
            if not row:
                fail(404, 'Ambulance not found.')
            if busy(db, org, vehicle=vehicle_id):
                fail(409, 'This ambulance is on an active trip. Edit it after the trip.')
            check_vehicle(db, org, body, vehicle_id)
            data = store.decrypt(row['payload'])
            data.update(registration=body.registration.strip(), category=body.category,
                        equipment=sorted(set(body.equipment)), notes=body.notes.strip())
            status = row['status'] if row['driver_id'] == body.driver_id else 'offline'
            db.execute('UPDATE sos_vehicles SET driver_id=?,status=?,registration_hash=?,payload=? WHERE id=?',
                       (body.driver_id, status, plate_hash(body.registration), store.encrypt(data), vehicle_id))
            event(db, user['id'], vehicle_id, 'vehicle.updated')
            return vehicle_out(db, db.execute('SELECT * FROM sos_vehicles WHERE id=?', (vehicle_id,)).fetchone())

    @app.get('/api/sos/account')
    def account(user=Depends(auth)):
        with store.db() as db:
            pending = db.execute('SELECT 1 FROM sos_must_change WHERE user_id=?', (user['id'],)).fetchone()
            state = db.execute('SELECT payload FROM states WHERE user_id=?', (user['id'],)).fetchone()
            name = store.decrypt(state['payload']).get('name') if state else None
        return {'name': name, 'must_change_password': bool(pending)}

    @app.post('/api/sos/account/password', status_code=204)
    def change_password(body: PasswordChange, user=Depends(auth)):
        if body.new == body.current:
            fail(422, 'Choose a password different from the one-time password.')
        if not verify_password(body.current, user['password']):
            fail(403, 'The current password is not correct.')
        with store.db() as db:
            db.execute('BEGIN IMMEDIATE')
            db.execute('UPDATE users SET password=? WHERE id=?', (password_hash(body.new), user['id']))
            db.execute('DELETE FROM sos_must_change WHERE user_id=?', (user['id'],))
            event(db, user['id'], user['id'], 'account.password_changed')
