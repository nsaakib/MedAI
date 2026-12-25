import io
import json

import pytest
from cryptography.fernet import Fernet
from fastapi import HTTPException
from fastapi.testclient import TestClient
from PIL import Image

from app import groq_rx
from app.main import create_app

SYNTHETIC = json.dumps({"medicines": [
    {"medicine": "Tab. Napa 500mg", "strength": "", "dosage_form": "", "frequency": "1+1+1",
     "meal": "খাবারের পরে", "duration": "৫ দিন", "route": "", "special_instruction": ""},
    {"medicine": "Ovocat-DX", "frequency": "0+0+1", "meal": "", "duration": ""},
    {"medicine": "Zqxwvut", "frequency": "", "meal": "before meal"},
    {"medicine": "", "frequency": "1+0+1"},
    "not a medicine",
]}, ensure_ascii=False)


def test_candidates_keep_the_written_name_and_flag_risky_fields():
    items = [c for c in map(groq_rx.to_candidate, groq_rx.parse(SYNTHETIC)) if c]
    assert [c["name"] for c in items] == ["Napa", "Ovocat-DX", "Zqxwvut"]
    napa, close, unknown = items
    assert napa["form"] == "Tab" and napa["strength"] == "500mg" and napa["meal"] == "খাবার পরে"
    assert napa["check"] == ["frequency", "duration"] and napa["suggested_name"] == ""
    assert napa["generic"]  # known brand
    # A near brand is only offered; the name as written stays.
    assert close["suggested_name"] == "Ovocal-DX" and close["check"][0] == "name"
    assert unknown["suggested_name"] == "" and unknown["generic"] == "" and unknown["meal"] == "খাবার আগে"


def test_unreadable_reply_is_an_error_not_an_empty_list():
    with pytest.raises(ValueError):
        groq_rx.parse('{"answer": "none"}')


@pytest.fixture
def setup(tmp_path, monkeypatch):
    app = create_app(tmp_path, Fernet.generate_key(), ocr_enabled=False)
    store = app.state.store
    user = store.create_user("one@example.com", "Long-password-123", "One")
    h = {"Authorization": "Bearer " + store.session(user)}
    c = TestClient(app)
    image = io.BytesIO()
    Image.new("RGB", (50, 50), "white").save(image, format="PNG")
    r = c.post("/api/documents", headers=h, files={"file": ("image.png", image.getvalue(), "image/png")},
               data={"client_id": "test-rx", "kind": "Prescription", "language": "eng"})
    assert r.status_code == 201
    sent = []
    monkeypatch.setattr(groq_rx, "ask", lambda image: sent.append(image) or ("test-model", SYNTHETIC))
    app.state.ocr_adapter = groq_rx.extract
    return c, h, r.json()["id"], sent


real_ask = groq_rx.ask


def test_provider_counters_keep_missing_values_and_provider_total():
    from app.usage import counts
    assert counts({}) == {"input": None, "output": None, "total": None}
    assert counts({"usage": {"prompt_tokens": 9}})["total"] is None
    assert counts({"prompt_eval_count": 4, "eval_count": 2})["total"] == 6
    assert counts({"usageMetadata": {"promptTokenCount": 4, "candidatesTokenCount": 3,
                                      "totalTokenCount": 12}})["total"] == 12


def test_usage_trace_is_private_and_tracks_actual_calls(setup, monkeypatch):
    import httpx
    c, h, doc, _ = setup
    monkeypatch.setattr(groq_rx, "ask", real_ask)
    monkeypatch.setenv("GROQ_API_KEY", "secret-example")
    response = httpx.Response(200, json={
        "usage": {"prompt_tokens": 19, "completion_tokens": 7, "total_tokens": 26},
        "choices": [{"message": {"content": SYNTHETIC}}],
    })
    monkeypatch.setattr(httpx, "post", lambda *a, **kw: response)
    path = f"/api/documents/{doc}/extract"
    c.post(path, headers=h)
    r = c.post(path, headers=h, json={"allow_cloud": True})
    assert r.status_code == 200
    history = c.get("/api/ai-usage", headers=h)
    assert any(item["task"] == "Prescription vision" for item in history.json()["configured"])
    recent, consent, upload = history.json()["events"]
    assert upload["route"] == "/api/documents"
    assert "provider" not in upload["steps"][0]
    assert recent["id"] == r.headers["x-usage-id"]
    assert recent["route"] == "/api/documents/{identifier}/extract"
    assert recent["steps"][0]["total"] == 26
    assert recent["steps"][1]["count"] == 3
    assert consent["steps"] == [{"label": "Awaiting cloud consent", "count": None}]
    assert all(v not in history.text for v in [doc, "Napa", "secret-example", "base64"])
    assert c.get("/api/ai-usage").status_code == 401
    store = c.app.state.store
    second = store.create_user("two@example.com", "Long-password-123", "Two")
    other = {"Authorization": "Bearer " + store.session(second)}
    assert c.get("/api/ai-usage", headers=other).json()["events"] == []
    response = httpx.Response(429)
    assert c.post(path, headers=h, json={"allow_cloud": True}).status_code == 429
    failed = c.get("/api/ai-usage", headers=h).json()["events"][0]
    assert failed["steps"][0]["total"] is None and failed["status"] == 429


def test_photo_is_sent_only_after_the_user_agrees(setup):
    c, h, doc, sent = setup
    assert c.get("/api/extraction/capabilities", headers=h).json()["cloud_provider"] == "Groq"
    r = c.post(f"/api/documents/{doc}/extract", headers=h)
    assert r.status_code == 200 and r.json()["status"] == "consent_required" and sent == []
    r = c.post(f"/api/documents/{doc}/extract", headers=h, json={"allow_cloud": False}).json()
    assert r["status"] == "consent_required" and sent == []
    r = c.post(f"/api/documents/{doc}/extract", headers=h, json={"allow_cloud": True}).json()
    assert len(sent) == 1 and r["status"] == "ready" and r["review_required"] is True
    assert [x["name"] for x in r["candidates"]] == ["Napa", "Ovocat-DX", "Zqxwvut"]
    assert r["candidates"][1]["suggested_name"] == "Ovocal-DX"
    assert c.get("/api/state", headers=h).json()["state"]["medicines"] == []


def test_quota_message_reaches_the_user(setup, monkeypatch):
    c, h, doc, _ = setup

    def busy(image):
        raise HTTPException(429, "Too many prescriptions are being read right now. Wait a minute and retry.")

    monkeypatch.setattr(groq_rx, "ask", busy)
    r = c.post(f"/api/documents/{doc}/extract", headers=h, json={"allow_cloud": True})
    assert r.status_code == 429 and "Wait a minute" in r.json()["detail"]
