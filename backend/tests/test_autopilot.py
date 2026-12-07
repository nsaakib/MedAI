import pytest

from app import sos_autopilot
from app.sos_dispatch import now, purge_old_trips
from tests.test_dispatch_regression import account, client_for, configure, partner, request


@pytest.fixture(autouse=True)
def no_routing(monkeypatch):
    monkeypatch.delenv('MEDAI_SOS_SANDBOX_ROUTING_URL', raising=False)


def setup(tmp_path, name, mode='full', fix=(23.80, 90.40), **rules):
    app, c = client_for(tmp_path)
    p = partner(c, name)
    if fix:
        located(c, p, fix)
    if mode:
        r = c.put(p[2] + '/autopilot', headers=p[0], json={'mode': mode, **rules})
        assert r.status_code == 200, r.json()
    return app, c, p


def located(c, p, fix):
    body = {'lat': fix[0], 'lng': fix[1], 'accuracy': 15, 'observed_at': now()}
    assert c.post(f'/api/sos/driver/{p[5]}/availability-location', headers=p[1], json=body).status_code == 204


def run(app):
    return sos_autopilot.run_once(app.state.store, sandbox=True)


def info(c, p, trip):
    board = c.post(p[2] + '/board', headers=p[0]).json()
    return board, next(r for r in board['requests'] if r['id'] == trip['id'])


def test_off_by_default_and_settings_are_validated(tmp_path):
    app, c, p = setup(tmp_path, 'ap_off', mode=None)
    assert c.get(p[2] + '/autopilot', headers=p[0]).json() == {'mode': 'off', 'wait': 30, 'max_km': 10}
    assert c.put(p[2] + '/autopilot', headers=p[0], json={'mode': 'full', 'wait': 5}).status_code == 422
    assert c.put(p[2] + '/autopilot', headers=p[1], json={'mode': 'full'}).status_code in (403, 404)  # drivers cannot
    trip = request(c, account(c, 'ap_off_patient'), 'ap_off_trip_00001')
    assert run(app) == 0
    assert info(c, p, trip)[1]['status'] == 'queued'


def test_full_mode_assigns_the_nearest_suitable_ambulance_and_explains_why(tmp_path):
    app, c, p = setup(tmp_path, 'ap_full')
    trip = request(c, account(c, 'ap_full_patient'), 'ap_full_trip_0001')
    assert run(app) == 1
    board, r = info(c, p, trip)
    assert r['status'] == 'awaiting_driver' and r['assignment']['ambulance_id'] == p[4]
    entry = r['autopilot']['log'][0]
    assert entry['kind'] == 'assigned' and entry['vehicle'] == p[4]
    assert entry['basis'] == 'straight' and entry['km'] == 2.2  # no routing: straight line, and it says so
    assert board['autopilot']['assigned_today'] == 1
    # The driver gets the usual offer, with only the rounded straight-line hint.
    assert c.get(p[3], headers=p[1]).json()[0]['offer']['straight_km'] == 2.0


def test_backup_mode_waits_for_the_operator_first(tmp_path):
    app, c, p = setup(tmp_path, 'ap_backup', mode='backup', wait=30)
    trip = request(c, account(c, 'ap_backup_patient'), 'ap_backup_trip_01')
    assert run(app) == 0
    _, r = info(c, p, trip)
    assert r['autopilot']['acts_at'] is not None and r['autopilot']['acts_at'] - now() > 20
    with app.state.store.db() as db:
        db.execute('UPDATE sos_requests SET updated=updated-31 WHERE id=?', (trip['id'],))
    assert run(app) == 1
    assert info(c, p, trip)[1]['status'] == 'awaiting_driver'


def test_operator_can_take_a_request_over(tmp_path):
    app, c, p = setup(tmp_path, 'ap_manual', mode='backup', wait=15)
    trip = request(c, account(c, 'ap_manual_patient'), 'ap_manual_trip_01')
    assert c.post(p[2] + '/requests/' + trip['id'] + '/manual', headers=p[0]).json() == {'held': 'operator'}
    with app.state.store.db() as db:
        db.execute('UPDATE sos_requests SET updated=updated-60 WHERE id=?', (trip['id'],))
    assert run(app) == 0
    _, r = info(c, p, trip)
    assert r['status'] == 'queued' and r['autopilot']['held'] == 'operator' and r['autopilot']['acts_at'] is None
    # The operator still assigns as usual.
    assert c.post(p[2] + '/requests/' + trip['id'] + '/assign', headers=p[0], json={}).status_code == 200


def test_never_assigns_a_higher_category_by_itself(tmp_path):
    app, c, p = setup(tmp_path, 'ap_upgrade')
    assert configure(c, p, 'advanced').status_code == 200
    trip = request(c, account(c, 'ap_upgrade_patient'), 'ap_upgrade_trip_1')
    assert run(app) == 1
    board, r = info(c, p, trip)
    assert r['status'] == 'queued' and r['autopilot']['held'] == 'upgrade'
    assert r['autopilot']['log'][0] == {**r['autopilot']['log'][0], 'kind': 'human', 'reason': 'upgrade'}
    assert board['autopilot']['to_people_today'] == 1


def test_no_located_ambulance_or_too_far_goes_to_people(tmp_path):
    app, c, p = setup(tmp_path, 'ap_none', fix=None)
    trip = request(c, account(c, 'ap_none_patient'), 'ap_none_trip_0001')
    run(app)
    assert info(c, p, trip)[1]['autopilot']['held'] == 'none'

    app, c, p = setup(tmp_path / 'far', 'ap_far', fix=(23.88, 90.40), max_km=5)  # about 11 km away
    trip = request(c, account(c, 'ap_far_patient'), 'ap_far_trip_00001')
    run(app)
    _, r = info(c, p, trip)
    assert r['status'] == 'queued' and r['autopilot']['held'] == 'too_far'


def test_after_two_refusals_a_person_decides(tmp_path):
    app, c, p = setup(tmp_path, 'ap_refuse')
    # Without permission to try other partners, a refused request returns to this partner's queue.
    trip = request(c, account(c, 'ap_refuse_patient'), 'ap_refuse_trip_01', consent=False)
    for attempt in range(2):
        assert run(app) == 1
        offer = c.get(p[3], headers=p[1]).json()[0]['assignment']['id']
        assert c.post(p[3] + '/' + offer, headers=p[1], json={'action': 'reject', 'reason': 'Flat tyre'}).status_code == 200
        assert c.post(f'/api/sos/driver/{p[5]}/duty', headers=p[1], json={'on': True}).status_code == 200
        located(c, p, (23.80, 90.40))
    # After a refusal the autopilot carries on at once, but not past two.
    assert run(app) == 1
    _, r = info(c, p, trip)
    assert r['status'] == 'queued' and r['autopilot']['held'] == 'rejections'


def test_partner_with_autopilot_is_staffed_without_an_operator_online(tmp_path):
    app, c, p = setup(tmp_path, 'ap_staff', mode=None)
    with app.state.store.db() as db:
        db.execute("UPDATE sos_members SET last_seen=0 WHERE role='operator'")
    patient = account(c, 'ap_staff_patient')
    assert request(c, patient, 'ap_staff_trip_001')['status'] == 'no_coverage'
    assert c.put(p[2] + '/autopilot', headers=p[0], json={'mode': 'backup'}).status_code == 200
    with app.state.store.db() as db:
        db.execute("UPDATE sos_members SET last_seen=0 WHERE role='operator'")
    assert request(c, patient, 'ap_staff_trip_002')['status'] == 'queued'


def test_autopilot_records_are_deleted_with_the_trip(tmp_path):
    app, c, p = setup(tmp_path, 'ap_purge', fix=None)
    trip = request(c, account(c, 'ap_purge_patient'), 'ap_purge_trip_001')
    run(app)
    with app.state.store.db() as db:
        db.execute("UPDATE sos_requests SET status='no_coverage',updated=updated-? WHERE id=?", (91 * 86400, trip['id']))
        assert purge_old_trips(db) == 1
        for table in ('sos_autopilot_hold', 'sos_autopilot_log'):
            assert db.execute(f'SELECT COUNT(*) FROM {table}').fetchone()[0] == 0
