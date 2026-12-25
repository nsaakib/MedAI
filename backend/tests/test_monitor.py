from cryptography.fernet import Fernet
from fastapi.testclient import TestClient
from app.main import create_app


def test_live_monitor(tmp_path):
    app = create_app(tmp_path, Fernet.generate_key(), ocr_enabled=False)
    store = app.state.store
    owner = store.create_user("demo@example.org", "password-test-10", "Demo")
    h = {"Authorization": "Bearer " + store.session(owner)}
    with TestClient(app) as client:
        assert "monitor.js" in client.get("/monitor").text
        assert client.get("/static/monitor/monitor.js").status_code == 200
        assert client.get("/api/ai-usage").status_code == 401
        assert client.get("/api/ai-usage", headers=h).json()["events"] == []
        client.get("/api/state", headers=h)
        first = client.get("/api/ai-usage", headers=h).json()
        assert len(first["events"]) == 1 and first["events"][0]["route"] == "/api/state"
        url = "/api/ai-usage?after=" + first["events"][0]["id"]
        assert client.get(url, headers=h).json()["events"] == []
        client.get("/api/documents", headers=h)
        diff = client.get(url, headers=h).json()
        assert not diff["reset"] and len(diff["events"]) == 1
        assert diff["events"][0]["route"] == "/api/documents"
        assert diff["running"] == []
