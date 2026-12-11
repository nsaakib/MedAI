import json
import os

from cryptography.fernet import Fernet
from fastapi.testclient import TestClient

from app import doctor_directory
from app.main import create_app


def row(i, division='Dhaka'):
    return {'doctor_id': f'D{i}', 'full_name': f'Dr. Test {i}', 'hospital_id': 'H1',
            'hospital_name': 'Test Hospital', 'division': division, 'specialties': 'Cardiology',
            'source_url': f'https://example.org/doctor/{i}'}


def test_server_list_updates_without_restart_and_survives_bad_edit(tmp_path, monkeypatch):
    file = tmp_path / 'directory.json'
    file.write_text(json.dumps([row(1)]), encoding='utf-8')
    monkeypatch.setenv('MEDAI_DOCTOR_DIRECTORY', str(file))
    monkeypatch.setenv('MEDAI_SOS_ENABLED', '0')
    app = create_app(str(tmp_path / 'data'), Fernet.generate_key().decode())
    with TestClient(app) as c:
        first = c.get('/api/doctors').json()   # public: no sign-in needed
        assert first['count'] == 1 and first['doctors'][0]['full_name'] == 'Dr. Test 1'

        file.write_text(json.dumps([row(1), row(2, 'Rajshahi')]), encoding='utf-8')
        os.utime(file, (1, 2_000_000_000))
        assert c.get('/api/doctors').json()['count'] == 2

        file.write_text('[{"full_name": "broken"}]', encoding='utf-8')
        os.utime(file, (1, 2_000_000_100))
        assert c.get('/api/doctors').json()['count'] == 2  # last good list kept


def test_validation_rejects_rows_without_a_source():
    bad = row(1) | {'source_url': 'http://insecure.example'}
    for rows in ([], [bad], [{'full_name': 'x'}]):
        try:
            doctor_directory.validate(rows)
        except ValueError:
            continue
        raise AssertionError(f'accepted {rows}')


def test_shipped_directory_is_valid():
    monkey = os.environ.pop('MEDAI_DOCTOR_DIRECTORY', None)
    try:
        assert len(doctor_directory.validate(json.loads(doctor_directory.path().read_text(encoding='utf-8')))) >= 50
    finally:
        if monkey:
            os.environ['MEDAI_DOCTOR_DIRECTORY'] = monkey


def test_ratings_one_per_account_and_hidden_until_three(tmp_path, monkeypatch):
    file = tmp_path / 'directory.json'
    file.write_text(json.dumps([row(1), row(2)]), encoding='utf-8')
    monkeypatch.setenv('MEDAI_DOCTOR_DIRECTORY', str(file))
    monkeypatch.setenv('MEDAI_SOS_ENABLED', '0')
    app = create_app(str(tmp_path / 'data'), Fernet.generate_key().decode())
    with TestClient(app) as c:
        def account(n):
            r = c.post('/api/auth/register', json={'email': f'rater{n}@example.test', 'name': 'Synthetic',
                                                   'password': 'Synthetic-password-2026'})
            return {'Authorization': 'Bearer ' + r.json()['token']}

        a, b, d = account(1), account(2), account(3)
        assert c.post('/api/doctors/rating', json={'doctor': 'D1:H1', 'stars': 5}).status_code == 401
        assert c.post('/api/doctors/rating', headers=a, json={'doctor': 'X:H1', 'stars': 5}).status_code == 404
        assert c.post('/api/doctors/rating', headers=a, json={'doctor': 'D1:H1', 'stars': 6}).status_code == 422

        r = c.post('/api/doctors/rating', headers=a, json={'doctor': 'D1:H1', 'stars': 5}).json()
        assert r['count'] == 1 and r['average'] is None          # too few to publish
        c.post('/api/doctors/rating', headers=a, json={'doctor': 'D1:H1', 'stars': 1})   # change, not a 2nd vote
        c.post('/api/doctors/rating', headers=b, json={'doctor': 'D1:H1', 'stars': 4})
        r = c.post('/api/doctors/rating', headers=d, json={'doctor': 'D1:H1', 'stars': 4}).json()
        assert r['count'] == 3 and r['average'] == 3.0

        public = c.get('/api/doctors/ratings').json()
        assert public['ratings'] == {'D1:H1': {'count': 3, 'average': 3.0}}
        assert c.get('/api/doctors/ratings/mine', headers=a).json()['ratings'] == {'D1:H1': 1}

        c.post('/api/doctors/rating', headers=a, json={'doctor': 'D1:H1', 'stars': 0})   # remove
        assert c.get('/api/doctors/ratings').json()['ratings']['D1:H1'] == {'count': 2, 'average': None}
