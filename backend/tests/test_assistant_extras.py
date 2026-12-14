import json

import pytest
from cryptography.fernet import Fernet
from fastapi import HTTPException
from fastapi.testclient import TestClient

from app import assistant_extras
from app.main import create_app

STATE = {
    'name': 'Synthetic', 'email': 'extras@example.test', 'selected_ids': ['m1', 'm2'],
    'medicines': [
        {'id': 'm1', 'name': 'Napa', 'strength': '500 mg', 'frequency': '1+0+1', 'meal': 'after meal',
         'quantity': 10, 'unit_price_minor': 120, 'verified': True, 'price_confirmed': True},
        {'id': 'm2', 'name': 'Seclo', 'strength': '20 mg', 'frequency': '1+0+0', 'quantity': 14,
         'unit_price_minor': 0, 'verified': True},
    ],
    'reminders': [{'id': 'r1', 'medicine_id': 'm1', 'hour': 8, 'minute': 15, 'enabled': True}],
}


@pytest.fixture
def chat(tmp_path, monkeypatch):
    monkeypatch.setenv('MEDAI_AI_PROVIDER', 'groq')
    monkeypatch.setenv('GROQ_API_KEY', 'test-only-not-a-real-key')
    monkeypatch.setenv('MEDAI_SOS_ENABLED', '0')
    app = create_app(str(tmp_path), Fernet.generate_key().decode())
    with TestClient(app) as c:
        r = c.post('/api/auth/register', json={'email': 'extras@example.test', 'name': 'Synthetic',
                                               'password': 'Synthetic-password-2026'})
        h = {'Authorization': 'Bearer ' + r.json()['token']}
        assert c.post('/api/sync', headers=h, json={'event_id': 'extras-sync-1', 'base_version': 0,
                                                    'state': STATE}).status_code == 200
        n = iter(range(100))

        def ask(question, **kw):
            body = {'question': question, 'consent': True, 'language': 'auto',
                    'request_id': f'extras-{next(n):04d}', **kw}
            r = c.post('/api/assistant/threads/new', headers=h, json=body)
            assert r.status_code == 200, r.text
            return r.json()['turns'][-1]
        yield ask


def test_medicine_question_uses_saved_list_not_reports(chat, monkeypatch):
    seen = []
    monkeypatch.setattr(assistant_extras, 'complete',
                        lambda p: seen.append(p) or 'Take Napa [M1] at 08:15 (M2).')
    turn = chat('Which medicines am I taking and when?', use_records=True)
    payload = json.loads(seen[0][-1]['content'])
    names = [m['name'] for m in payload['saved_medicine_list_untrusted']]
    assert names == ['Napa', 'Seclo']
    assert payload['saved_medicine_list_untrusted'][0]['reminder_times'] == ['08:15']
    assert payload['saved_medicine_list_untrusted'][1]['confirmed_unit_price'] == 'not known'
    assert turn['answer'] == 'Take Napa at 08:15.'


def test_medicine_list_still_shown_when_ai_is_down(chat, monkeypatch):
    def down(p):
        raise HTTPException(503, 'down')
    monkeypatch.setattr(assistant_extras, 'complete', down)
    answer = chat('আমার ওষুধগুলো কখন খেতে হবে?', use_records=True)['answer']
    assert 'Napa' in answer and '08:15' in answer and 'Seclo' in answer


def test_medicine_question_without_records_asks_to_enable_them(chat, monkeypatch):
    monkeypatch.setattr(assistant_extras, 'complete', lambda p: pytest.fail('no model call'))
    assert 'Use my health records' in chat('How much will my medicines cost?')['answer']


def test_general_question_gets_an_answer_instead_of_upload_prompt(chat, monkeypatch):
    monkeypatch.setattr(assistant_extras, 'complete', lambda p: '## Cholesterol\n- A fat-like substance.')
    answer = chat('কোলেস্টেরল কী?')['answer']
    assert 'Cholesterol' in answer and 'রিপোর্ট আপলোড' not in answer


def test_how_to_question_keeps_doctor_cards_and_adds_answer(chat, monkeypatch):
    monkeypatch.setattr(assistant_extras, 'complete', lambda p: 'Eat less salt.')
    turn = chat('How can I keep my blood pressure under control?')
    # The model cited no source, so the answer is labelled general information.
    assert turn['answer'].startswith('General information') and turn['answer'].endswith('Eat less salt.')
    assert turn['references'] == []


def test_intents():
    assert assistant_extras.medicine_intent('amar oshudh kokhon khabo')
    assert assistant_extras.medicine_intent('How much will my medicines cost?')
    assert not assistant_extras.medicine_intent('What is paracetamol?')
    assert assistant_extras.wants_information('কীভাবে প্রেশার কমাব?')
    assert not assistant_extras.wants_information('I need a heart doctor?')
