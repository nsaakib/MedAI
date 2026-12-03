from tests.test_dispatch_regression import account, client_for, partner, body, request


def test_operator_adds_driver_who_must_set_a_password(tmp_path):
    _, c = client_for(tmp_path)
    p = partner(c, 'fleet_center')
    org = p[5]
    outsider = account(c, 'fleet_outsider')
    base = f'/api/sos/partner/{org}'
    assert c.get(base + '/drivers', headers=outsider).status_code == 404
    assert c.post(base + '/drivers', headers=p[0], json={'name': 'Rahim', 'phone': '01811111111'}).status_code == 422
    made = c.post(base + '/drivers', headers=p[0], json={'name': 'Rahim', 'phone': '01700000001'})
    assert made.status_code == 201
    driver = made.json()
    assert driver['login'] == '01700000001' and len(driver['password']) == 14
    assert c.post(base + '/drivers', headers=p[0], json={'name': 'Again', 'phone': '01700000001'}).status_code == 409
    listed = {d['id']: d for d in c.get(base + '/drivers', headers=p[0]).json()}
    assert listed[driver['id']]['password_pending'] is True
    assert 'password' not in listed[driver['id']]

    login = c.post('/api/auth/login', json={'email': '01700000001@driver.medai.local', 'password': driver['password']})
    assert login.status_code == 200
    headers = {'Authorization': 'Bearer ' + login.json()['token']}
    assert c.get('/api/sos/account', headers=headers).json()['must_change_password'] is True
    # Dispatch work is refused until the driver chooses their own password.
    assert c.get(f'/api/sos/driver/{org}/jobs', headers=headers).status_code == 403
    same = {'current': driver['password'], 'new': driver['password']}
    assert c.post('/api/sos/account/password', headers=headers, json=same).status_code == 422
    wrong = {'current': 'not-the-password', 'new': 'a fresh driver password'}
    assert c.post('/api/sos/account/password', headers=headers, json=wrong).status_code == 403
    good = {'current': driver['password'], 'new': 'a fresh driver password'}
    assert c.post('/api/sos/account/password', headers=headers, json=good).status_code == 204
    assert c.get(f'/api/sos/driver/{org}/jobs', headers=headers).status_code == 200

    reset = c.post(base + f"/drivers/{driver['id']}/reset-password", headers=p[0]).json()
    assert reset['password'] != driver['password']
    # Resetting signs the driver out and requires a new password again.
    assert c.get('/api/sos/account', headers=headers).status_code == 401
    with c.app.state.store.db() as db:
        actions = [r[0] for r in db.execute("SELECT action FROM sos_events WHERE target=? ORDER BY id", (driver['id'],))]
    assert actions[0] == 'driver.added' and 'driver.password_reset' in actions


def test_vehicle_enrolment_and_edit_rules(tmp_path):
    _, c = client_for(tmp_path)
    p = partner(c, 'vehicle_center')
    org = p[5]
    base = f'/api/sos/partner/{org}'
    d1 = c.post(base + '/drivers', headers=p[0], json={'name': 'Karim', 'phone': '01700000002'}).json()
    d2 = c.post(base + '/drivers', headers=p[0], json={'name': 'Salma', 'phone': '01700000003'}).json()
    car = {'registration': 'Dhaka Metro CHA 11-2233', 'category': 'advanced',
           'equipment': ['oxygen', 'monitor'], 'driver_id': d1['id']}
    assert c.post(base + '/vehicles', headers=p[0], json=car | {'equipment': ['laser']}).status_code == 422
    added = c.post(base + '/vehicles', headers=p[0], json=car)
    assert added.status_code == 201
    vehicle = added.json()
    assert vehicle['id'].startswith('TEST-') and vehicle['status'] == 'offline'
    assert vehicle['driver']['name'] == 'Karim'
    same_plate = car | {'registration': 'dhaka metro cha 112233', 'driver_id': d2['id']}
    assert c.post(base + '/vehicles', headers=p[0], json=same_plate).status_code == 409
    assert c.post(base + '/vehicles', headers=p[0], json=car | {'registration': 'Other 1'}).status_code == 409
    moved = c.put(base + '/vehicles/' + vehicle['id'], headers=p[0], json=car | {'driver_id': d2['id']}).json()
    assert moved['driver']['name'] == 'Salma' and moved['status'] == 'offline'
    ids = [v['id'] for v in c.get(base + '/vehicles', headers=p[0]).json()]
    assert vehicle['id'] in ids and p[4] in ids


def test_driver_on_a_trip_cannot_be_deactivated(tmp_path):
    _, c = client_for(tmp_path)
    p = partner(c, 'busy_center')
    org = p[5]
    base = f'/api/sos/partner/{org}'
    patient = account(c, 'busy_patient')
    trip = request(c, patient, 'busy_trip_00000001')
    c.post(p[2] + '/requests/' + trip['id'] + '/assign', headers=p[0], json={'vehicle_id': p[4]})
    driver = c.get(base + '/vehicles', headers=p[0]).json()[0]['driver_id']
    assert c.post(base + f'/drivers/{driver}/active?active=false', headers=p[0]).status_code == 409
    assert c.put(base + '/vehicles/' + p[4], headers=p[0], json={
        'registration': 'SANDBOX 2', 'category': 'basic', 'equipment': [], 'driver_id': driver}).status_code == 409


def test_profile_update_is_audited_and_scoped(tmp_path):
    _, c = client_for(tmp_path)
    p = partner(c, 'profile_center')
    other = partner(c, 'profile_other', loc=(23.7, 90.3))
    base = f'/api/sos/partner/{p[5]}/profile'
    assert c.get(base, headers=other[0]).status_code == 404
    data = {'name': 'Renamed Center', 'address': 'Fictional road 1', 'phone': '01700000000', 'lat': 23.79, 'lng': 90.41}
    updated = c.put(base, headers=p[0], json=data).json()
    assert updated['name'] == 'TEST · Renamed Center' and updated['lat'] == 23.79
    assert updated['counts']['vehicles'] == 1
    assert c.put(base, headers=p[0], json=data | {'phone': '01911111111'}).status_code == 422


def test_portal_fonts_are_whitelisted(tmp_path):
    _, c = client_for(tmp_path)
    assert c.get('/sos/fonts/NotoSansBengali.ttf').status_code == 200
    assert c.get('/sos/fonts/..%2Fapp%2Fmain.py').status_code == 404
