"""Find Arogga product pages without a browser.

Arogga's search page is drawn by JavaScript, so reading it needs a headless
browser, which the free Render server cannot run. Arogga's public sitemap
(allowed by its robots.txt) lists every product page with a readable slug such
as /product/8867/gluvan-plus-500-tablet-500mg-50mg, so a brand is looked up in
that list instead. Prices are still read fresh from each product page, and
every listing is still checked for exact brand, strength and form.

A copy of the list ships with the server (arogga_products.json, refreshed by
tools/build_arogga_index.py); a running server also refreshes it from the
sitemap once it is older than REFRESH_AFTER.
"""
import json
import logging
import re
import threading
import time
from pathlib import Path
from urllib.request import Request, urlopen

BASE = 'https://www.arogga.com'
SITEMAP = BASE + '/sitemap.xml'
FILE = Path(__file__).with_name('arogga_products.json')
REFRESH_AFTER = 3 * 86400
AGENT = 'MedAI/0.3 (user-requested medicine price lookup)'
PRODUCT = re.compile(r'<loc>https://www\.arogga\.com/product/(\d+)/([a-z0-9%_-]+)</loc>')

_lock = threading.Lock()
_state = {'items': None, 'built': 0, 'refreshing': False}
log = logging.getLogger(__name__)


def _get(url):
    with urlopen(Request(url, headers={'User-Agent': AGENT}), timeout=30) as response:
        return response.read(20_000_000).decode('utf-8', errors='replace')


def fetch_all():
    """[[id, slug], ...] for every product page in the public sitemap."""
    index = _get(SITEMAP)
    parts = [u for u in re.findall(r'<loc>([^<]+)</loc>', index)
             if re.fullmatch(r'https://www\.arogga\.com/sitemap/\d+\.xml', u)]
    items = {}
    for part in parts:
        for pid, slug in PRODUCT.findall(_get(part)):
            items[int(pid)] = slug
    if len(items) < 1000:
        raise ValueError('The sitemap listed too few products.')
    return [[pid, items[pid]] for pid in sorted(items)]


def _load():
    with _lock:
        if _state['items'] is None:
            data = json.loads(FILE.read_text(encoding='utf-8'))
            _state['items'], _state['built'] = data['products'], data['built']
        stale = time.time() - _state['built'] > REFRESH_AFTER and not _state['refreshing']
        if stale:
            _state['refreshing'] = True
    if stale:
        threading.Thread(target=_refresh, daemon=True).start()
    return _state['items']


def _refresh():
    try:
        items = fetch_all()
        with _lock:
            _state['items'], _state['built'] = items, int(time.time())
    except Exception:
        log.warning('Arogga product list refresh failed; the saved list stays in use.')
        with _lock:
            _state['built'] = int(time.time()) - REFRESH_AFTER + 3600  # retry in an hour
    finally:
        with _lock:
            _state['refreshing'] = False


def count():
    try:
        return len(_load())
    except (OSError, ValueError, KeyError):
        return 0


def available():
    try:
        return bool(_load())
    except (OSError, ValueError, KeyError):
        return False


def _words(text):
    text = re.sub(r'(?<=\d),(?=\d{3})', '', text.casefold())  # 40,000 -> 40000
    return re.findall(r'[a-z0-9]+(?:\.[0-9]+)?', text)


def search(query, limit=12):
    """Product pages whose slug starts with the brand words of the query.

    "gluvan plus 500mg" -> slugs starting with "gluvan-plus-", best first:
    the more of the query's numbers the slug contains, the earlier it comes."""
    words = _words(query)
    brand = []
    for w in words:
        if re.search(r'\d', w) and brand:
            break
        brand.append(w)
    if not brand:
        return []
    numbers = [w for w in words[len(brand):] if re.search(r'\d', w)]
    prefix = '-'.join(brand)
    found = []
    for pid, slug in _load():
        if slug == prefix or slug.startswith(prefix + '-'):
            parts = slug.split('-')
            score = sum(1 for n in numbers for p in parts if re.sub(r'[a-z]+$', '', p) == re.sub(r'[a-z]+$', '', n))
            found.append((-score, len(slug), pid, slug))
    found.sort()
    return [{'source_url': f'{BASE}/product/{pid}/{slug}', 'title': slug.replace('-', ' ')}
            for _, _, pid, slug in found[:limit]]
