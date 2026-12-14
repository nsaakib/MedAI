"""Measure the health RAG on the test questions.

Usage (from backend/):
  python -m tools.rag_eval [out.json]          offline steps only: no model calls
  python -m tools.rag_eval --model [out.json]  model rewriting + judge (uses Groq quota)

Reports:
- retrieval hit@5: an expected MedlinePlus topic is among the top 5 found;
- routing: health questions go to the library, the other questions do not;
- with --model also kept hit (the judge kept an expected topic) and CRAG
  correct ("enough" for covered questions, "not enough" for e.g. typhoid).
"""
import json
import os
import sys
import time
from pathlib import Path

from app import rag

HERE = Path(__file__).resolve().parents[1] / 'tests' / 'rag_eval'


def paced(messages, _last=[0.0]):
    # Groq's free tier: tokens per minute, and 100 requests a day per model.
    wait = 7.0 - (time.time() - _last[0])
    if wait > 0:
        time.sleep(wait)
    _last[0] = time.time()
    from app.report_rag import complete
    return complete(messages)


def main(args):
    use_model = '--model' in args
    out = next((a for a in args if not a.startswith('--')), None)
    if use_model:
        os.environ['MEDAI_RAG_MODEL_STEPS'] = '1'
    rows = json.loads((HERE / 'health_questions.json').read_text(encoding='utf-8'))
    other = json.loads((HERE / 'other_questions.json').read_text(encoding='utf-8'))
    results = []
    for q in rows:
        english, phrases, health = rag.plan(q['question'], [], paced)
        found = rag.search(phrases)
        kept, enough = rag.rerank(english, found, paced) if use_model and found else (found, None)
        expect = set(q['expect'])
        top5 = [c['topic']['title'] for c in found[:5]]
        r = dict(question=q['question'], language=q['language'], english=english, phrases=phrases,
                 health=health, top5=top5, hit5=bool(expect & set(top5)) if expect else None)
        if use_model:
            r.update(kept=[c['topic']['title'] for c in kept], enough=enough,
                     kept_hit=bool(expect & {c['topic']['title'] for c in kept}) if expect else None,
                     crag_ok=(enough == bool(expect)))
        results.append(r)
        print('✓' if r['hit5'] is not False and health else '✗', q['language'], q['question'], '→', top5[:3],
              '' if health else '(routed away)', flush=True)
    routed_away = []
    for q in other:
        _, _, health = rag.plan(q, [], paced)
        routed_away.append(not health)
        print('✓' if not health else '✗', 'other', q, '(health)' if health else '', flush=True)
    covered = [r for r in results if r['hit5'] is not None]
    by = lambda lang: [r for r in covered if r['language'] == lang]
    pct = lambda xs, key: f"{100 * sum(bool(x[key]) for x in xs) / max(1, len(xs)):.0f}%"
    summary = {
        'mode': 'model' if use_model else 'offline',
        'questions': len(results),
        'hit@5': pct(covered, 'hit5'),
        **{f'hit@5 {lang}': pct(by(lang), 'hit5') for lang in ('en', 'bn', 'banglish')},
        'health routed to library': pct(results, 'health'),
        'other questions kept out': f'{100 * sum(routed_away) / max(1, len(other)):.0f}%',
    }
    if use_model:
        summary.update(kept_hit=pct(covered, 'kept_hit'), crag_correct=pct(results, 'crag_ok'))
    print(json.dumps(summary, ensure_ascii=False, indent=1))
    if out:
        Path(out).write_text(json.dumps({'summary': summary, 'results': results}, ensure_ascii=False, indent=1),
                             encoding='utf-8')


if __name__ == '__main__':
    main(sys.argv[1:])
