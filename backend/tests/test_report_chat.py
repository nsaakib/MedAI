import pytest
import httpx
from cryptography.fernet import Fernet
from fastapi.testclient import TestClient
from app.main import create_app
from app import report_chat, report_rag
from test_api import register


def seed(store, owner, identifier, text):
    report = {'id':identifier, 'kind':'Lab Report', 'created':100,
              'ocr_text':text, 'report_type':'cbc', 'report_title':'Blood count',
              'report_date':'2026-11-12'}
    with store.db() as db:
        db.execute('INSERT INTO documents VALUES(?,?,?,?)',
                   (identifier, owner, store.encrypt(report), 100))


def body(**extra):
    return {'question':'Explain my blood count', 'request_id':'request-0001', 'consent':True, **extra}


def test_scope_persistence_consent_and_idempotency(tmp_path, monkeypatch):
    key = Fernet.generate_key()
    calls = []
    def generate(messages):
        calls.append(messages)
        assert 'SECRET-OTHER-PATIENT' not in str(messages)
        assert 'Hemoglobin 12' in str(messages)
        return 'Your report lists hemoglobin 12 [R1]. Verify OCR against the original.'
    monkeypatch.setattr(report_chat, 'generate', generate)
    with TestClient(create_app(tmp_path, key, False)) as c:
        headers, user = register(c)
        stranger, other = register(c, 'other@example.com')
        store = c.app.state.store
        # Authentication response exposes state user_id; resolve directly from DB.
        with store.db() as db:
            owners = [r['id'] for r in db.execute('SELECT id FROM users ORDER BY rowid')]
        seed(store, owners[0], 'own-report', 'CBC\nHemoglobin 12 g/dL')
        seed(store, owners[1], 'other-report', 'SECRET-OTHER-PATIENT')
        assert c.post('/api/report-chat', json=body()).status_code == 401
        assert c.post('/api/report-chat', headers=headers, json=body(consent=False)).status_code == 422
        assert c.post('/api/report-chat', headers=headers, json=body(document_ids=['other-report'])).status_code == 404
        first = c.post('/api/report-chat', headers=headers, json=body())
        assert first.status_code == 200, first.text
        assert first.json()['sources'][0]['document_id'] == 'own-report'
        assert c.post('/api/report-chat', headers=headers, json=body()).json() == first.json()
        assert len(calls) == 1
        assert c.post('/api/report-chat', headers=headers, json=body(question='Different')).status_code == 409
        assert c.get('/api/report-chat', headers=stranger).json()['turns'] == []
        with store.db() as db:
            raw = db.execute('SELECT payload FROM report_chats').fetchone()['payload']
            assert b'hemoglobin' not in raw
    with TestClient(create_app(tmp_path, key, False)) as c:
        assert len(c.get('/api/report-chat', headers=headers).json()['turns']) == 1
        assert c.delete('/api/report-chat', headers=stranger).status_code == 200
        assert len(c.get('/api/report-chat', headers=headers).json()['turns']) == 1
        assert c.delete('/api/report-chat', headers=headers).status_code == 200
        assert c.get('/api/report-chat', headers=headers).json()['turns'] == []
        assert len(c.get('/api/documents', headers=headers).json()) == 1


def no_provider(monkeypatch):
    for name in ('GROQ_API_KEY', 'MEDAI_REPORT_PROVIDER', 'MEDAI_AI_PROVIDER'):
        monkeypatch.delenv(name, raising=False)


def reply(status, **kw):
    return httpx.Response(status, request=httpx.Request('POST', report_rag.GROQ_URL), **kw)


def groq(monkeypatch, key='secret-test-key'):
    no_provider(monkeypatch)
    monkeypatch.setenv('MEDAI_REPORT_PROVIDER', 'groq')
    monkeypatch.setenv('GROQ_API_KEY', key)


def test_missing_configuration_shows_report_details_not_a_fake_reply(tmp_path, monkeypatch):
    # Without an AI provider the chat still works, but only shows the report's own text
    # with a setup note. It never invents an AI explanation.
    no_provider(monkeypatch)
    with TestClient(create_app(tmp_path, Fernet.generate_key(), False)) as c:
        h, _ = register(c)
        with c.app.state.store.db() as db:
            owner = db.execute('SELECT id FROM users').fetchone()['id']
        seed(c.app.state.store, owner, 'report-1', 'Hemoglobin 12 g/dL')
        state = c.get('/api/report-chat', headers=h).json()
        assert state['rag']['generation_configured'] is False and state['turns'] == []
        answer = c.post('/api/report-chat', headers=h, json=body(document_ids=['report-1'])).json()['answer']
        assert 'GROQ_API_KEY' in answer and 'Hemoglobin 12' in answer


@pytest.mark.parametrize('status,expected', [(429,429),(401,503),(500,503)])
def test_provider_error_does_not_expose_payload(monkeypatch, status, expected):
    groq(monkeypatch)
    monkeypatch.setattr(httpx, 'post', lambda *a, **kw: reply(status, text='secret-test-key'))
    with pytest.raises(report_rag.HTTPException) as error:
        report_rag.complete([])
    assert error.value.status_code == expected
    assert 'secret-test-key' not in error.value.detail


def test_provider_timeout_and_malformed(monkeypatch):
    groq(monkeypatch, 'test-key')
    def timeout(*a, **kw):
        raise httpx.ReadTimeout('private')
    monkeypatch.setattr(httpx, 'post', timeout)
    with pytest.raises(report_rag.HTTPException) as e:
        report_rag.complete([])
    assert e.value.status_code == 503 and 'private' not in e.value.detail
    monkeypatch.setattr(httpx, 'post', lambda *a, **kw: reply(200, json={'choices': []}))
    with pytest.raises(report_rag.HTTPException) as e:
        report_rag.complete([])
    assert e.value.status_code == 503


def test_provider_success_request_contract(monkeypatch):
    groq(monkeypatch, 'test-key')
    def provider(url, **kw):
        assert url == 'https://api.groq.com/openai/v1/chat/completions'
        assert kw['headers']['Authorization'] == 'Bearer test-key'
        assert kw['follow_redirects'] is False and kw['timeout'] <= 65
        assert kw['json']['messages'] == [{'role':'user','content':'Hi'}]
        return reply(200, json={'choices':[{'message':{'content':'Explanation'}}]})
    monkeypatch.setattr(httpx, 'post', provider)
    assert report_rag.complete([{'role':'user','content':'Hi'}]) == 'Explanation'


@pytest.mark.parametrize('question,expected', [
    ('আমার রিপোর্ট বুঝিয়ে বলুন', 'bn'),
    ('আমার CBC ও HbA1c report বুঝিয়ে বলুন', 'bn'),
    ('amar report ta bujhiye bolun', 'bn'),
    ('Explain my report in Bengali', 'bn'),
    ('What does CBC mean?', 'en'),
    ('আমার রিপোর্ট explain in English', 'en'),
])
def test_current_message_language(question, expected):
    assert report_chat.reply_language(question) == expected


def test_explicit_language_override():
    assert report_chat.reply_language('Explain CBC', 'bn') == 'bn'
    assert report_chat.reply_language('আমার রিপোর্ট', 'en') == 'en'


def test_language_rule_is_added_once_without_retry(monkeypatch):
    # Values, units and citations stay Latin inside a Bengali answer, so the answer
    # is not rejected or retried by a script-ratio check.
    calls = []
    def fake(messages):
        calls.append(messages)
        return 'Hemoglobin 12 g/dL [R1]'
    monkeypatch.setattr(report_chat, 'generate', fake)
    system = [{'role':'system','content':'Medical report assistant'}]
    assert report_chat.answer_in_language(system, 'bn') == 'Hemoglobin 12 g/dL [R1]'
    assert len(calls) == 1 and 'Bengali script' in calls[0][0]['content']
    assert system[0]['content'] == 'Medical report assistant'  # caller's messages unchanged


@pytest.mark.parametrize('question,expected', [
    ('amar matha betha korche ki korbo', 'bn'),
    ('pressure kom hole ki khabo', 'bn'),
    ('ei oshudh ta kokhon khabo', 'bn'),
    ('What is the normal age to check cholesterol?', 'en'),
    ('Is it safe to take this before food?', 'en'),
])
def test_banglish(question, expected):
    assert report_chat.reply_language(question) == expected


def test_language_follows_the_conversation():
    # A short reply keeps the conversation's language.
    assert report_chat.reply_language('ok', previous='bn') == 'bn'
    assert report_chat.reply_language('2', previous='en') == 'en'
    # After "banglay dao", English questions still get Bangla answers.
    assert report_chat.reply_language('What about my sugar?', locked='bn') == 'bn'
    # Asking again switches back.
    assert report_chat.reply_language('english e bolo', locked='bn') == 'en'


@pytest.mark.parametrize('question,switch,only', [
    ('banglay dao', 'bn', True),
    ('bangla te bolo please', 'bn', True),
    ('বাংলায় দাও', 'bn', True),
    ('In English please', 'en', True),
    ('english e dao', 'en', True),
    ('ইংরেজিতে বলো', 'en', True),
    ('Explain my CBC report in Bangla', 'bn', False),
    ('amar pressure kemon', None, False),
])
def test_language_switch_requests(question, switch, only):
    assert report_chat.asked_language(question) == switch
    assert report_chat.only_language_request(question) is only
