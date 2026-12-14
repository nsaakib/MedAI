"""Advanced RAG: library search quality and the corrective fallback."""
import json
from pathlib import Path

import pytest
from fastapi import HTTPException

from app import rag

QUESTIONS = json.loads((Path(__file__).parent / 'rag_eval' / 'health_questions.json').read_text(encoding='utf-8'))


def test_search_finds_the_right_topic_from_rewritten_phrases():
    """With good English phrases (what the rewriter should give), the right
    MedlinePlus topic is in the top 5 for nearly every question."""
    covered = [q for q in QUESTIONS if q['expect']]
    hits = [q['question'] for q in covered
            if {c['topic']['title'] for c in rag.search([q['question'], *q['search']], 5)} & set(q['expect'])]
    misses = [q['question'] for q in covered if q['question'] not in hits]
    assert len(hits) / len(covered) >= 0.9, misses


def test_bm25_and_fusion_basics():
    index = rag.BM25([rag.tokens('dengue fever mosquito'), rag.tokens('high blood pressure salt')])
    assert index.search(rag.tokens('blood pressures'))[0][0] == 1
    assert rag.fuse([['a', 'b'], ['b', 'c']])[0] == 'b'


def fake_llm(plan, judge, answer='ok'):
    calls = []

    def complete(messages):
        calls.append(messages[0]['content'])
        if 'prepare searches' in messages[0]['content']:
            return json.dumps(plan)
        if 'judge search results' in messages[0]['content']:
            return json.dumps(judge)
        return answer
    return complete, calls


def test_one_model_call_per_question_by_default():
    """Groq's free tier allows 100 requests a day, so a question costs one call:
    offline rewriting, and the answer call itself judges the sources."""
    complete, calls = fake_llm({}, {}, 'Fever and rash [M1].')
    answer, refs = rag.health_answer('ডেঙ্গুর লক্ষণ কী?', [], 'bn', complete, 'FORMAT')
    assert len(calls) == 1 and 'cite them inline as [M1]' in calls[0]
    assert answer == 'Fever and rash [M1].'
    assert refs[0]['title'] == 'Dengue' and refs[0]['url'].startswith('https://medlineplus.gov/')


def test_uncited_answer_is_labelled_general_information():
    """CRAG: when the model uses none of the sources, no source is shown and
    the answer carries the general-information label."""
    complete, _ = fake_llm({}, {}, 'Typhoid usually lasts ...')
    answer, refs = rag.health_answer('টাইফয়েড কতদিন থাকে?', [], 'bn', complete, 'FORMAT')
    assert refs == [] and answer.startswith('সাধারণ তথ্য')
    complete, _ = fake_llm({}, {}, 'General information (not from a specific source)\n\nIt depends.')
    answer, _ = rag.health_answer('How long does typhoid last?', [], 'en', complete, 'FORMAT')
    assert answer.count('General information') == 1


@pytest.mark.parametrize('question', ['hi', 'write a poem about rain', 'what is the weather today',
                                      'amake ekta golpo bolo'])
def test_not_a_health_question_skips_retrieval(question):
    complete, calls = fake_llm({}, {})
    assert rag.health_answer(question, [], 'en', complete, 'FORMAT') == (None, [])
    assert calls == []


def test_short_follow_up_borrows_the_earlier_topic():
    _, phrases, health = rag.plan('eta keno hoy?', ['matha betha korche ki korbo'], None)
    assert health and 'Headache' in {c['topic']['title'] for c in rag.search(phrases, 5)}


def test_model_steps_when_enabled(monkeypatch):
    monkeypatch.setenv('MEDAI_RAG_MODEL_STEPS', '1')
    complete, calls = fake_llm({'health': True, 'question': 'symptoms of dengue', 'search': ['dengue symptoms']},
                               {'keep': [0], 'enough': True}, 'Fever [M1].')
    _, refs = rag.health_answer('ডেঙ্গুর লক্ষণ কী?', [], 'bn', complete, 'FORMAT')
    assert len(calls) == 3 and refs[0]['title'] == 'Dengue'
    # A judge that says "not enough" means no sources are sent at all.
    complete, calls = fake_llm({'health': True, 'question': 'typhoid', 'search': ['typhoid fever']},
                               {'keep': [], 'enough': False}, 'x')
    answer, refs = rag.health_answer('টাইফয়েড কতদিন থাকে?', [], 'bn', complete, 'FORMAT')
    assert refs == [] and 'No trusted source matched' in calls[-1] and answer.startswith('সাধারণ তথ্য')


def test_model_steps_out_of_quota_fall_back_offline(monkeypatch):
    monkeypatch.setenv('MEDAI_RAG_MODEL_STEPS', '1')
    monkeypatch.setattr(rag.time, 'sleep', lambda s: None)
    def complete(messages):
        raise HTTPException(429, 'quota')
    english, phrases, health = rag.plan('matha betha korche ki korbo', [], complete)
    assert 'headache' in english and health
    assert 'Headache' in {c['topic']['title'] for c in rag.search(phrases, 5)}
    assert rag.rerank('migraine', rag.search(['migraine']), complete) == ([], False)


def test_offline_rewriting_covers_the_test_questions():
    """Bangla and Banglish questions reach the right topic with no model call."""
    covered = [q for q in QUESTIONS if q['expect']]
    misses = [q['question'] for q in covered
              if not {c['topic']['title'] for c in rag.search(rag.offline_plan(q['question'], [])[1], 5)}
              & set(q['expect'])]
    assert len(misses) <= len(covered) // 10, misses
    assert all(rag.offline_plan(q['question'], [])[2] for q in QUESTIONS)


def test_glossary_handles_both_unicode_spellings():
    assert rag.glossary_phrases('ডায়াবেটিস') == rag.glossary_phrases('ডায়াবেটিস') == ['diabetes']


def test_report_chunks_rank_by_rewritten_phrases():
    order = rag.rank_chunks(['blood glucose hba1c'], ['Report: Lipid profile. Cholesterol 210',
                                                       'Report: Diabetes panel. HbA1c 7.2 glucose 160'])
    assert order[0] == 1
