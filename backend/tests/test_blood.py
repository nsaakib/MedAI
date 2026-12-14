import time

from cryptography.fernet import Fernet
from fastapi.testclient import TestClient

from app import blood_push
from app.main import create_app


def test_blood_request_flow(tmp_path, monkeypatch):
    monkeypatch.setenv('MEDAI_SOS_ENABLED', '0')
    sent = []
    monkeypatch.setattr(blood_push, 'send', lambda tokens, action, rid, *a, **k: sent.append((action, sorted(tokens))))
    app = create_app(str(tmp_path / 'data'), Fernet.generate_key().decode())
    with TestClient(app) as c:
        def account(n, group=None, district='Dhaka', last=None):
            r = c.post('/api/auth/register', json={'email': f'blood{n}@example.test', 'name': 'Synthetic',
                                                   'password': 'Synthetic-password-2026'})
            h = {'Authorization': 'Bearer ' + r.json()['token']}
            if group:
                assert c.put('/api/blood/me', headers=h, json={
                    'blood_group': group, 'district': district, 'name': f'Donor {n}',
                    'phone': f'0171100000{n}', 'last_donated': last}).status_code == 200
                c.post('/api/blood/device', headers=h, json={'token': f'token-{n}-' + 'x' * 20})
            return h

        asker = account(0)
        d1, d2, d3, d4 = (account(i, 'B+') for i in range(1, 5))
        other_group = account(5, 'A+')
        far = account(6, 'B+', district='Rajshahi')
        rested = account(7, 'B+', last=time.strftime('%Y-%m-%d'))
        need = {'blood_group': 'B+', 'district': 'Dhaka', 'bags': 1, 'hospital': 'Dhaka Medical College',
                'lat': 23.72, 'lng': 90.39, 'needed_by': int(time.time()) + 7200,
                'name': 'Asker', 'phone': '01711999999'}
        req = c.post('/api/blood/requests', headers=asker, json=need).json()
        rid = req['id']
        # Only same group, same district, rested donors get it.
        assert req['reached'] == 4
        assert sent[-1][0] == 'new' and len(sent[-1][1]) == 4
        assert c.get('/api/blood/feed', headers=other_group).json()['matching'] == []
        assert c.get('/api/blood/feed', headers=far).json()['matching'] == []
        assert c.get('/api/blood/feed', headers=rested).json()['matching'] == []
        assert c.get(f'/api/blood/requests/{rid}', headers=other_group).status_code == 404
        seen = c.get('/api/blood/feed', headers=d1).json()['matching'][0]
        assert seen['requester']['phone'] == '01711999999' and 'responders' not in seen

        # 1 bag: one donor + two backups fills it.
        assert c.post(f'/api/blood/requests/{rid}/respond', headers=d1, json={'role': 'donor'}).json()['my_role'] == 'donor'
        assert c.post(f'/api/blood/requests/{rid}/respond', headers=d2, json={'role': 'donor'}).json()['my_role'] == 'backup'
        sent.clear()
        full = c.post(f'/api/blood/requests/{rid}/respond', headers=d3, json={'role': 'backup'}).json()
        assert full['status'] == 'full'
        assert ('close', ['token-4-' + 'x' * 20]) in sent          # d4's alert is taken away
        assert c.get('/api/blood/feed', headers=d4).json()['matching'] == []
        assert c.post(f'/api/blood/requests/{rid}/respond', headers=d4, json={}).status_code == 404

        # The asker sees who answered, with phones.
        mine = c.get(f'/api/blood/requests/{rid}', headers=asker).json()
        assert [(p['role'], p['phone']) for p in mine['responders']] == [
            ('donor', '01711000001'), ('backup', '01711000002'), ('backup', '01711000003')]

        # The donor cannot come: the first backup moves up, the request reopens.
        sent.clear()
        after = c.delete(f'/api/blood/requests/{rid}/respond', headers=d1).json()
        assert after['status'] == 'open' and after['donors'] == 1 and after['backups'] == 1
        assert ('promoted', ['token-2-' + 'x' * 20]) in sent
        reopened = [s for s in sent if s[0] == 'new']
        assert reopened and 'token-1-' + 'x' * 20 not in reopened[0][1] and 'token-4-' + 'x' * 20 in reopened[0][1]
        assert c.get('/api/blood/feed', headers=d4).json()['matching'][0]['id'] == rid

        # Closing takes it away from everyone.
        assert c.post(f'/api/blood/requests/{rid}/close', headers=d2).status_code == 403
        assert c.post(f'/api/blood/requests/{rid}/close', headers=asker).json()['status'] == 'closed'
        assert c.get('/api/blood/feed', headers=d4).json()['matching'] == []

        # Turning it off stops new requests reaching this donor.
        me = c.get('/api/blood/me', headers=d4).json()['donor']
        c.put('/api/blood/me', headers=d4, json={**{k: me[k] for k in ('blood_group', 'district', 'name', 'phone')},
                                                 'available': False})
        again = c.post('/api/blood/requests', headers=asker, json=need).json()
        assert again['reached'] == 3                                 # d1, d2, d3; not d4 (off) or the rested one
