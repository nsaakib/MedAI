from cryptography.fernet import Fernet
from fastapi.testclient import TestClient

from app import pilot_server


def settings(tmp_path, monkeypatch, base='https://pilot.example.ts.net'):
    for name in ('GROQ_API_KEY', 'MEDAI_AI_PROVIDER', 'MEDAI_REPORT_PROVIDER'):
        monkeypatch.delenv(name, raising=False)
    file = tmp_path / '.env.pilot'
    file.write_text(f'MEDAI_ENCRYPTION_KEY={Fernet.generate_key().decode()}\nMEDAI_DATA_DIR={tmp_path / "data"}\n'
                    f'MEDAI_SOS_ENABLED=1\nMEDAI_SOS_PUBLIC_BASE_URL={base}\nMEDAI_OCR_ENABLED=false\n')
    monkeypatch.setattr(pilot_server, 'SETTINGS', file)
    for name in ('MEDAI_ENCRYPTION_KEY', 'MEDAI_DATA_DIR', 'MEDAI_SOS_ENABLED', 'MEDAI_SOS_PUBLIC_BASE_URL', 'MEDAI_OCR_ENABLED'):
        monkeypatch.delenv(name, raising=False)


def test_pilot_refuses_without_an_https_address(tmp_path, monkeypatch):
    settings(tmp_path, monkeypatch, base='http://pilot.example.ts.net')
    try:
        pilot_server.create()
        raise AssertionError('started without https')
    except SystemExit as stop:
        assert 'https' in str(stop)


def test_pilot_exposes_only_the_ambulance_service(tmp_path, monkeypatch):
    settings(tmp_path, monkeypatch)
    with TestClient(pilot_server.create(), base_url='https://pilot.example.ts.net') as c:
        assert c.get('/health').status_code == 200
        page = c.get('/sos/privacy')
        assert page.status_code == 200 and '90' in page.text and c.get('/sos/privacy.css').status_code == 200
        assert c.get('/api/sos/config').json()['mode'] == 'live'
        r = c.post('/api/auth/register', json={'name': 'Pilot', 'email': 'p@example.com', 'password': 'Long-password-123'})
        assert r.status_code == 201
        h = {'Authorization': 'Bearer ' + r.json()['token']}
        assert c.get('/api/state', headers=h).status_code == 200
        assert c.get('/api/documents', headers=h).status_code == 200
        for method, path in (('POST', '/api/documents'), ('POST', '/api/ocr-pilot/scan'), ('POST', '/api/report-chat'),
                             ('POST', '/api/market/resolve'), ('GET', '/docs/admin'), ('GET', '/api/statistics')):
            assert c.request(method, path, headers=h).status_code == 404, path
