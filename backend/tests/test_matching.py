from app.sos_dispatch import now
from tests.test_dispatch_regression import account, body, client_for, configure, partner, request


def board_row(c, p, trip):
    return next(x for x in c.post(p[2] + '/board', headers=p[0]).json()['requests'] if x['id'] == trip['id'])


def test_silent_available_ambulance_goes_offline_and_is_audited(tmp_path):
    app, c = client_for(tmp_path)
    p = partner(c, 'signal_center')
    fleet = c.post(p[2] + '/board', headers=p[0]).json()['fleet']
    assert fleet[0]['status'] == 'available' and fleet[0]['last_signal'] is not None
    # A driver who keeps sharing location keeps the ambulance available.
    with app.state.store.db() as db:
        db.execute('UPDATE sos_vehicle_signal SET at=? WHERE vehicle_id=?', (now() - 590, p[4]))
    fix = {'lat': 23.781, 'lng': 90.401, 'observed_at': now()}
    org = p[5]
    assert c.post(f'/api/sos/driver/{org}/availability-location', headers=p[1], json=fix).status_code == 204
    assert c.post(p[2] + '/board', headers=p[0]).json()['fleet'][0]['status'] == 'available'
    # Ten minutes of silence: offline, with the reason shown and logged.
    with app.state.store.db() as db:
        db.execute('UPDATE sos_vehicle_signal SET at=? WHERE vehicle_id=?', (now() - 601, p[4]))
    fleet = c.post(p[2] + '/board', headers=p[0]).json()['fleet']
    assert fleet[0]['status'] == 'offline' and fleet[0]['auto_offline'] is True
    with app.state.store.db() as db:
        actions = [r[0] for r in db.execute('SELECT action FROM sos_events WHERE target=?', (p[4],))]
    assert 'fleet.auto_offline_no_signal' in actions
    patient = account(c, 'signal_patient')
    assert request(c, patient, 'signal_trip_000001')['status'] == 'no_coverage'
    refused = c.post(f'/api/sos/driver/{org}/availability-location', headers=p[1], json=fix | {'observed_at': now()})
    assert refused.status_code == 409
    # The operator marking it available starts a new grace period.
    assert c.post(p[2] + '/fleet/' + p[4], headers=p[0], json={'status': 'available'}).status_code == 200
    fleet = c.post(p[2] + '/board', headers=p[0]).json()['fleet']
    assert fleet[0]['status'] == 'available' and fleet[0]['auto_offline'] is False


def test_category_upgrade_needs_operator_confirmation(tmp_path):
    app, c = client_for(tmp_path)
    p = partner(c, 'upgrade_center')
    assert configure(c, p, 'advanced').status_code == 200
    patient = account(c, 'upgrade_patient')
    trip = request(c, patient, 'upgrade_trip_00001')
    assert trip['status'] == 'queued' and trip['org']['id'] == p[5]
    row = board_row(c, p, trip)
    assert row['recommended'] == [] and row['upgrades'][0]['id'] == p[4]
    assign = p[2] + '/requests/' + trip['id'] + '/assign'
    assert c.post(assign, headers=p[0], json={}).status_code == 409  # never picked automatically
    assert c.post(assign, headers=p[0], json={'vehicle_id': p[4]}).status_code == 409
    held = c.post(assign, headers=p[0], json={'vehicle_id': p[4], 'upgrade': True})
    assert held.status_code == 200 and held.json()['assignment']['category'] == 'advanced'
    with app.state.store.db() as db:
        actions = [r[0] for r in db.execute('SELECT action FROM sos_events WHERE target=?', (trip['id'],))]
    assert 'operator_approved_category_upgrade' in actions
    # Advanced and neonatal requests are never served by another category.
    other = account(c, 'neonatal_patient')
    assert request(c, other, 'neonatal_trip_0001', category='neonatal', equipment=())['status'] == 'no_coverage'


def test_exact_category_partner_is_preferred_over_an_upgrade(tmp_path):
    _, c = client_for(tmp_path)
    near = partner(c, 'near_icu_only', loc=(23.781, 90.401))
    far = partner(c, 'far_basic', loc=(23.80, 90.42))
    assert configure(c, near, 'advanced').status_code == 200
    patient = account(c, 'exact_patient')
    assert request(c, patient, 'exact_trip_000001')['org']['id'] == far[5]


def test_recommendations_are_ranked_by_road_distance(tmp_path, monkeypatch):
    from app import sos_route

    monkeypatch.setenv('MEDAI_SOS_SANDBOX_ROUTING_URL', 'http://127.0.0.1:5000')
    app, c = client_for(tmp_path)
    main = partner(c, 'road_main')
    second = partner(c, 'road_second', loc=(23.60, 90.20))
    with app.state.store.db() as db:
        db.execute("UPDATE sos_members SET org_id=? WHERE org_id=? AND role='driver'", (main[5], second[5]))
        db.execute('UPDATE sos_vehicles SET org_id=? WHERE id=?', (main[5], second[4]))
        db.execute('UPDATE sos_orgs SET verified=0 WHERE id=?', (second[5],))
    org = main[5]
    # The first vehicle is closer in a straight line, but across the river by road.
    for headers, point in ((main[1], (23.7805, 90.4005)), (second[1], (23.79, 90.41))):
        fix = {'lat': point[0], 'lng': point[1], 'accuracy': 20, 'observed_at': now()}
        assert c.post(f'/api/sos/driver/{org}/availability-location', headers=headers, json=fix).status_code == 204
    calls = []

    class Table:
        def raise_for_status(self):
            pass

        def json(self):
            return {'distances': [[9200.0], [2100.0]], 'durations': [[900.0], [400.0]]}

    def table(url, **kwargs):
        calls.append(url)
        assert '/table/v1/driving/' in url and kwargs['params']['annotations'] == 'distance,duration'
        return Table()

    monkeypatch.setattr(sos_route.httpx, 'get', table)
    patient = account(c, 'road_patient')
    trip = request(c, patient, 'road_trip_0000001')
    row = board_row(c, main, trip)
    assert [v['id'] for v in row['recommended']] == [second[4], main[4]]
    assert [v['road_km'] for v in row['recommended']] == [2.1, 9.2]
    assert row['recommended'][1]['distance_km'] < row['recommended'][0]['distance_km']
    board_row(c, main, trip)
    assert len(calls) == 1  # cached until a vehicle sends a new fix
    held = c.post(main[2] + '/requests/' + trip['id'] + '/assign', headers=main[0], json={}).json()
    assert held['assignment']['ambulance_id'] == second[4]
    with app.state.store.db() as db:
        actions = [r[0] for r in db.execute('SELECT action FROM sos_events WHERE target=?', (trip['id'],))]
    assert 'operator_approved_road_distance' in actions


def test_routing_outage_falls_back_to_straight_line(tmp_path, monkeypatch):
    from app import sos_route

    monkeypatch.setenv('MEDAI_SOS_SANDBOX_ROUTING_URL', 'http://127.0.0.1:5000')
    _, c = client_for(tmp_path)
    p = partner(c, 'outage_center')
    fix = {'lat': 23.7805, 'lng': 90.4005, 'accuracy': 20, 'observed_at': now()}
    assert c.post(f'/api/sos/driver/{p[5]}/availability-location', headers=p[1], json=fix).status_code == 204

    def down(url, **kwargs):
        raise sos_route.httpx.ConnectError('router offline')

    monkeypatch.setattr(sos_route.httpx, 'get', down)
    trip = request(c, account(c, 'outage_patient'), 'outage_trip_00001')
    row = board_row(c, p, trip)
    assert row['recommended'][0]['road_km'] is None and row['recommended'][0]['distance_km'] is not None


def test_driver_duty_switch_controls_availability(tmp_path):
    app, c = client_for(tmp_path)
    p = partner(c, 'duty_center')
    base = f'/api/sos/driver/{p[5]}'
    assert c.get(base + '/vehicle', headers=p[1]).json()['status'] == 'available'
    assert c.post(base + '/duty', headers=p[1], json={'on': False}).json() == {'status': 'offline'}
    patient = account(c, 'duty_patient')
    assert request(c, patient, 'duty_trip_0000001')['status'] == 'no_coverage'
    assert c.post(base + '/duty', headers=p[1], json={'on': True}).json() == {'status': 'available'}
    with app.state.store.db() as db:
        actions = [r[0] for r in db.execute('SELECT action FROM sos_events WHERE target=?', (p[4],))]
    assert 'fleet.driver_off_duty' in actions and 'fleet.driver_on_duty' in actions
    # The operator's "out of service" is not overridden by the driver.
    c.post(p[2] + '/fleet/' + p[4], headers=p[0], json={'status': 'out_of_service'})
    assert c.post(base + '/duty', headers=p[1], json={'on': True}).status_code == 409
    assert c.get(base + '/vehicle', headers=account(c, 'duty_outsider')).status_code == 404


def test_vague_or_impossible_fixes_are_not_shown_live(tmp_path):
    app, c = client_for(tmp_path)
    p = partner(c, 'jump_center')
    url = f'/api/sos/driver/{p[5]}/availability-location'

    def fleet():
        return c.post(p[2] + '/board', headers=p[0]).json()['fleet'][0]

    good = {'lat': 23.7800, 'lng': 90.4000, 'accuracy': 20, 'observed_at': now() - 25}
    assert c.post(url, headers=p[1], json=good).status_code == 204
    with app.state.store.db() as db:
        db.execute('UPDATE sos_gps SET recorded=recorded-20')
    # 5 km in 20 seconds is 900 km/h: ignored, and the last good fix stays.
    jump = {'lat': 23.8250, 'lng': 90.4000, 'accuracy': 20, 'observed_at': now() - 15}
    assert c.post(url, headers=p[1], json=jump).status_code == 204
    assert fleet()['location']['lat'] == 23.78
    vague = {'lat': 23.7801, 'lng': 90.4001, 'accuracy': 900, 'observed_at': now() - 8}
    assert c.post(url, headers=p[1], json=vague).status_code == 204
    assert fleet()['location']['accuracy'] == 20
    # A plausible move (about 100 m in 20 s) is accepted.
    near = {'lat': 23.7809, 'lng': 90.4000, 'accuracy': 20, 'observed_at': now()}
    assert c.post(url, headers=p[1], json=near).status_code == 204
    assert fleet()['location']['lat'] == 23.7809


def test_driver_can_go_back_on_duty_after_finishing_a_trip(tmp_path):
    app, c = client_for(tmp_path)
    p = partner(c, 'after_trip_center')
    duty = f'/api/sos/driver/{p[5]}/duty'
    patient = account(c, 'after_trip_patient')
    trip = request(c, patient, 'after_trip_000001')
    held = c.post(p[2] + '/requests/' + trip['id'] + '/assign', headers=p[0], json={}).json()
    job = p[3] + '/' + held['assignment']['id']
    for action in ('accept', 'en_route', 'arrived', 'complete'):
        assert c.post(job, headers=p[1], json={'action': action}).status_code == 200
    assert c.get(f'/api/sos/driver/{p[5]}/vehicle', headers=p[1]).json()['status'] == 'busy'
    # Busy only because of the driver's own finished trip: the driver says when they are ready.
    assert c.post(duty, headers=p[1], json={'on': True}).json() == {'status': 'available'}
    # Busy set by the operator is not overridden by the driver.
    assert c.post(p[2] + '/fleet/' + p[4], headers=p[0], json={'status': 'busy'}).status_code == 200
    with app.state.store.db() as db:
        db.execute('UPDATE sos_assignments SET updated=updated-5')
    assert c.post(duty, headers=p[1], json={'on': True}).status_code == 409


def test_offer_shows_only_a_rounded_straight_line_distance(tmp_path):
    _, c = client_for(tmp_path)
    p = partner(c, 'hint_center')
    org = p[5]
    # About 2.2 km north of the sandbox pickup at 23.78, 90.40.
    fix = {'lat': 23.80, 'lng': 90.40, 'accuracy': 15, 'observed_at': now()}
    assert c.post(f'/api/sos/driver/{org}/availability-location', headers=p[1], json=fix).status_code == 204
    patient = account(c, 'hint_patient')
    trip = request(c, patient, 'hint_trip_0000001')
    assert c.post(p[2] + '/requests/' + trip['id'] + '/assign', headers=p[0], json={'vehicle_id': p[4]}).status_code == 200
    offer = c.get(p[3], headers=p[1]).json()[0]
    assert offer['status'] == 'awaiting_driver'
    assert offer['offer'] == {'straight_km': 2.0, 'category': 'basic', 'equipment': ['oxygen']}
    assert 'patient' not in offer and 'destination' not in offer
    # After accepting, the driver gets the real pickup and the hint is no longer needed.
    attempt = offer['assignment']['id']
    assert c.post(p[3] + '/' + attempt, headers=p[1], json={'action': 'accept'}).status_code == 200
    accepted = c.get(p[3], headers=p[1]).json()[0]
    assert 'offer' not in accepted and accepted['patient']['lat'] == 23.78


def test_finished_trips_are_deleted_after_90_days(tmp_path):
    from app.sos_dispatch import purge_old_trips
    app, c = client_for(tmp_path)
    p = partner(c, 'retention_center')
    patient = account(c, 'retention_patient')
    old = request(c, patient, 'retention_trip_01')
    held = c.post(p[2] + '/requests/' + old['id'] + '/assign', headers=p[0], json={}).json()
    job = p[3] + '/' + held['assignment']['id']
    for action in ('accept', 'en_route', 'arrived', 'complete'):
        assert c.post(job, headers=p[1], json={'action': action}).status_code == 200
    assert c.post(f'/api/sos/driver/{p[5]}/duty', headers=p[1], json={'on': True}).status_code == 200
    fresh = request(c, patient, 'retention_trip_02')
    day = 86400
    with app.state.store.db() as db:
        # The finished trip ended 91 days ago; the new one is still active.
        db.execute('UPDATE sos_requests SET updated=updated-? WHERE id=?', (91 * day, old['id']))
        db.execute('UPDATE sos_events SET created=created-? WHERE target<>?', (91 * day, fresh['id']))
        assert db.execute('SELECT COUNT(*) FROM sos_gps').fetchone()[0] == 0  # removed at trip end
        assert purge_old_trips(db) == 1
        assert purge_old_trips(db) == 0
        left = [r['id'] for r in db.execute('SELECT id FROM sos_requests')]
        assert left == [fresh['id']]
        assert not db.execute('SELECT 1 FROM sos_assignments WHERE request_id=?', (old['id'],)).fetchone()
        assert not db.execute('SELECT 1 FROM sos_events WHERE target=?', (old['id'],)).fetchone()
        assert not db.execute("SELECT 1 FROM sos_events WHERE action LIKE 'fleet.%'").fetchone()
        # Organization and account audit events are kept.
        assert db.execute("SELECT 1 FROM sos_events WHERE action NOT LIKE 'fleet.%'").fetchone()
