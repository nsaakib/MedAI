"""Build Med.ai's health library from the MedlinePlus Health Topics XML.

Usage:  python -I backend/tools/build_medlineplus.py <mplus_topics_YYYY-MM-DD.xml>

Only NLM-written English topic summaries are kept (public domain; credit
"Source: MedlinePlus, National Library of Medicine"). Links to other sites,
images, A.D.A.M. and drug monographs are not in the summaries and are not used.

Chunking (advanced RAG):
- split each summary at its own headings/paragraphs, never mid-sentence;
- every child chunk carries a context header (topic, other names, section),
  so a short paragraph is still findable by the topic's name;
- the whole summary is kept as the parent, sent to the model when a child is hit.
"""
import gzip
import html
import json
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

OUT = Path(__file__).resolve().parents[1] / 'app' / 'medlineplus_library.json.gz'
CHILD = 700        # characters per child chunk (about 120 words)
PARENT = 4000      # characters of the summary given to the model


def blocks(summary_html):
    """[(heading, paragraph text)] from the summary's HTML."""
    text = re.sub(r'(?i)<\s*(h[1-6])[^>]*>', '\n\x01', summary_html)
    text = re.sub(r'(?i)</\s*h[1-6]\s*>', '\x02\n', text)
    text = re.sub(r'(?i)<\s*li[^>]*>', '\n- ', text)
    text = re.sub(r'(?i)<\s*(p|ul|ol|br)[^>]*>', '\n', text)
    text = html.unescape(re.sub(r'<[^>]+>', '', text))
    heading, out = '', []
    for line in text.split('\n'):
        line = re.sub(r'\s+', ' ', line).strip()
        if not line:
            continue
        if line.startswith('\x01'):
            heading = line.strip('\x01\x02 ')
            continue
        out.append((heading, line.replace('\x02', '')))
    return out


def chunks(title, also, parts):
    """Paragraphs grouped under one heading, up to CHILD characters each."""
    out, current, heading = [], [], None
    for h, para in parts:
        size = sum(len(p) for p in current)
        if current and (h != heading or size + len(para) > CHILD):
            out.append((heading, ' '.join(current)))
            current = []
        heading = h
        current.append(para)
    if current:
        out.append((heading, ' '.join(current)))
    context = f'Topic: {title}.' + (f' Also called: {", ".join(also)}.' if also else '')
    return [{'context': context + (f' Section: {h}.' if h else ''), 'text': t} for h, t in out]


def main(path):
    root = ET.parse(path).getroot()
    topics = []
    for t in root.iter('health-topic'):
        if t.get('language') != 'English':
            continue
        summary = t.findtext('full-summary') or ''
        parts = blocks(summary)
        if not parts:
            continue
        title = t.get('title', '').strip()
        also = [a.text.strip() for a in t.findall('also-called') if a.text]
        groups = [g.text.strip() for g in t.findall('group') if g.text]
        mesh = [m.findtext('descriptor', '').strip() for m in t.findall('mesh-heading')]
        topics.append({
            'id': t.get('id'),
            'title': title,
            'url': t.get('url'),
            'also': also,
            'groups': groups,
            'terms': [m for m in mesh if m],
            'parent': '\n'.join((f'{h}: ' if h else '') + p for h, p in parts)[:PARENT],
            'chunks': chunks(title, also, parts),
        })
    topics.sort(key=lambda x: x['title'].lower())
    data = {
        'source': 'MedlinePlus, National Library of Medicine',
        'credit': 'Source: MedlinePlus, National Library of Medicine',
        'file': Path(path).name,
        'topics': topics,
    }
    with gzip.open(OUT, 'wt', encoding='utf-8') as f:
        json.dump(data, f, ensure_ascii=False, separators=(',', ':'))
    print(f'{len(topics)} topics, {sum(len(t["chunks"]) for t in topics)} chunks -> {OUT} '
          f'({OUT.stat().st_size // 1024} KB)')


if __name__ == '__main__':
    main(sys.argv[1])
