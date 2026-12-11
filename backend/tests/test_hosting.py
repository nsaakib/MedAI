"""Hosting without this PC: Render (throwaway disk) + Turso + portal on Cloudflare Pages."""
import importlib.util
from pathlib import Path

from cryptography.fernet import Fernet
from fastapi.testclient import TestClient

from app import dbcompat
from app.core import Store
from app.main import create_app

PORTAL = 'https://medai-portal.pages.dev'


def test_cors_allows_only_the_configured_portal(tmp_path, monkeypatch):
    monkeypatch.setenv('MEDAI_SOS_ENABLED', '0')
    monkeypatch.setenv('MEDAI_PORTAL_ORIGINS', PORTAL + ', http://insecure.example')
    app = create_app(str(tmp_path), Fernet.generate_key().decode())
    with TestClient(app) as c:
        pre = {'Access-Control-Request-Method': 'POST', 'Access-Control-Request-Headers': 'authorization,content-type'}
        ok = c.options('/api/auth/login', headers={'Origin': PORTAL, **pre})
        assert ok.status_code == 200 and ok.headers['access-control-allow-origin'] == PORTAL
        assert 'access-control-allow-credentials' not in ok.headers
        for origin in ('https://evil.example', 'http://insecure.example'):
            bad = c.options('/api/auth/login', headers={'Origin': origin, **pre})
            assert 'access-control-allow-origin' not in bad.headers


def test_no_cors_headers_unless_configured(tmp_path, monkeypatch):
    monkeypatch.setenv('MEDAI_SOS_ENABLED', '0')
    monkeypatch.delenv('MEDAI_PORTAL_ORIGINS', raising=False)
    app = create_app(str(tmp_path), Fernet.generate_key().decode())
    with TestClient(app) as c:
        r = c.get('/health', headers={'Origin': PORTAL})
        assert 'access-control-allow-origin' not in r.headers


def test_files_live_in_the_database_and_old_disk_files_still_open(tmp_path):
    store = Store(tmp_path, Fernet.generate_key())
    store.save_file('doc1', b'\xff\xd8 photo')
    assert store.load_file('doc1') == b'\xff\xd8 photo'
    assert not (store.files / 'doc1').exists()
    (store.files / 'old').write_bytes(store.cipher.encrypt(b'saved by v1'))   # earlier versions
    assert store.load_file('old') == b'saved by v1'
    try:
        store.load_file('missing')
        raise AssertionError('expected FileNotFoundError')
    except FileNotFoundError:
        pass


def test_turso_settings_validation(monkeypatch):
    monkeypatch.delenv('MEDAI_TURSO_URL', raising=False)
    assert dbcompat.turso_settings() is None
    monkeypatch.setenv('MEDAI_TURSO_URL', 'libsql://medai-test.turso.io')
    monkeypatch.setenv('MEDAI_TURSO_TOKEN', 't')
    try:   # a test run must never write to the real cloud database
        dbcompat.turso_settings()
        raise AssertionError('tests must be refused')
    except RuntimeError as e:
        assert 'tests' in str(e)
    monkeypatch.setenv('MEDAI_ALLOW_CLOUD_TESTS', '1')
    assert dbcompat.turso_settings() == ('libsql://medai-test.turso.io', 't')
    monkeypatch.setenv('MEDAI_TURSO_URL', 'http://plain.example')
    try:
        dbcompat.turso_settings()
        raise AssertionError('plain http must be refused')
    except RuntimeError:
        pass


def test_portal_site_build_points_at_the_api(tmp_path, monkeypatch):
    path = Path(__file__).resolve().parents[1] / 'tools' / 'build_portal_site.py'
    spec = importlib.util.spec_from_file_location('build_portal_site', path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    monkeypatch.setattr(mod, 'OUT', tmp_path / 'site')
    monkeypatch.setenv('MEDAI_API_URL', 'https://medai-api.onrender.com/')
    mod.main()
    page = (tmp_path / 'site' / 'sos' / 'portal.html').read_text(encoding='utf-8')
    assert '<meta name="medai-api" content="https://medai-api.onrender.com">' in page
    headers = (tmp_path / 'site' / '_headers').read_text(encoding='utf-8')
    assert "connect-src 'self' https://medai-api.onrender.com;" in headers
    for name in ('portal.js', 'portal-sw.js', 'privacy.html', 'fonts/Inter.ttf'):
        assert (tmp_path / 'site' / 'sos' / name).is_file()
    monkeypatch.setenv('MEDAI_API_URL', 'http://medai-api.onrender.com')
    try:
        mod.main()
        raise AssertionError('http API address must be refused')
    except SystemExit:
        pass
