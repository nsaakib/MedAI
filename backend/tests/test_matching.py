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
