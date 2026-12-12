"""Bounded public product discovery. No login, orders, or private API calls."""
import os
import re
import threading
import time
from itertools import permutations
from .bangla_rx import ascii_units, form_text, has_bangla, same_brand, transliterate
from .market import MarketConnectionError, MarketUnavailable, parse_search


# Rendering a search page takes a headless browser 30-50 s. Which listings a
# brand has changes rarely, so found listings are kept for a while; prices are
# still read fresh from each product page.
SEARCH_TTL = 6 * 3600
_searches = {}
_searches_lock = threading.Lock()


def rendered_search(url):
    with _searches_lock:
        cached = _searches.get(url)
        if cached and time.time() - cached[0] < SEARCH_TTL:
            return list(cached[1])
    items = _render(url)
    if items:
        with _searches_lock:
            if len(_searches) > 500:
                _searches.clear()
            _searches[url] = (time.time(), list(items))
    return items


def _render(url):
    try:
        from playwright.sync_api import sync_playwright
        with sync_playwright() as p:
            options = {'headless': True}
            if os.environ.get('MEDAI_CHROMIUM_PATH'):
                options['executable_path'] = os.environ['MEDAI_CHROMIUM_PATH']
            browser = p.chromium.launch(**options)
            try:
                page = browser.new_page()
                page.goto(url, wait_until='domcontentloaded', timeout=12000)
                page.locator('a[href*="/product/"]').first.wait_for(timeout=6500)
                return parse_search(page.content())
            finally:
                browser.close()
    except Exception as e:
        raise MarketUnavailable('Automatic supplier search is unavailable. Check the server browser installation or retry later.') from e


def brand_key(text, strength, pack=None):
    text = text.casefold().strip()
    if pack and pack > 1:
        text = re.sub(r"\s*\(\s*" + str(pack) + r"\s*\)\s*$", "", text)
    explicit = re.escape(re.sub(r"\s+", "", strength.casefold()))
    explicit = explicit.replace("mg", r"\s*mg").replace("mcg", r"\s*mcg")
    text = re.sub(r"(?<!\w)" + explicit + r"\s*$", "", text).strip()
    n = re.fullmatch(r"\s*(\d+(?:\.\d+)?)\s*(?:mg|mcg|g|iu)\s*", strength, re.I)
    if n:
        text = re.sub(r"(?<!\w)" + re.escape(n[1]) + r"\s*$", "", text).strip()
    parts = strength_parts(strength)
    if len(parts) > 1:
        # Combination listings name their strengths in short: "Bizoran 5/20".
        numbers = [re.match(r"\d+(?:\.\d+)?", p)[0] for p in parts]
        for order in permutations(numbers):
            short = r"\s*/\s*".join(map(re.escape, order))
            text = re.sub(r"(?<!\w)" + short + r"\s*$", "", text).strip()
            # The full strength in the listing's own order: "65mg+500mg".
            full = r"\s*\+\s*".join(re.escape(n) + r"\s*\w*" for n in order)
            text = re.sub(r"(?<!\w)" + full + r"\s*$", "", text).strip()
        # Combinations are also named after one ingredient: "Gluvan Plus 500"
        # for 500mg+50mg (checked after "5/20", so that is not cut in half).
        # The strength itself is still compared separately.
        for number in numbers:
            text = re.sub(r"(?<![\w/.])" + re.escape(number) + r"\s*$", "", text).strip()
    return re.sub(r"\s+", " ", text)


def strength_parts(strength):
    """The strengths of each ingredient, in a fixed order: "500mg+65mg" and
    "65 mg + 500 mg" give the same parts, so a combination matches whichever
    order the listing names its ingredients in."""
    parts = [re.sub(r"\s+", "", p).casefold() for p in re.split(r"\+", strength)]
    return sorted(p for p in parts if p)


def unitless_mg(strength, listed):
    """A prescription strength written without its unit, as doctors often do
    ("500/2.5"), matches only a listing whose every ingredient is in mg with
    exactly the same numbers. The user still confirms each match."""
    if re.search(r"[A-Za-zµ%]", strength):
        return None
    numbers = sorted(float(n) for n in re.findall(r"\d+(?:\.\d+)?", strength))
    parts = re.findall(r"(\d+(?:\.\d+)?)\s*([A-Za-zµ%]+)", ascii_units(listed))
    if not numbers or not parts or any(unit.casefold() != "mg" for _, unit in parts):
        return None
    if sorted(float(n) for n, _ in parts) != numbers:
        return None
    return listed


def exact_match(name, strength, form, q):
    from .purchase import form_key
    name, strength, form = ascii_units(name), ascii_units(strength), form_text(form)
    strength = unitless_mg(strength, q["strength"]) or strength
    if not re.search(r"[A-Za-zµ%]", strength) or strength_parts(strength) != strength_parts(ascii_units(q["strength"])):
        return False
    if not form_key(form) or form_key(form) != form_key(q["form"]):
        return False
    listing = brand_key(q["product_name"], strength, q.get("units_per_pack"))
    if has_bangla(name):
        return bool(listing) and same_brand(brand_key(name, strength), listing)
    name = brand_key(name, strength)
    return bool(name) and name == listing


# Known public listing URLs, verified from Arogga; only discovery hints.
# Each result is always rechecked against the current product page.
KNOWN_LISTINGS = {
    "napa": ["/product/12474/napa-500-tablet-500mg"],
    "zopride": ["/product/86910/zopride-50-tablet-50mg"],
    "exium": ["/product/54418/exium-40-10-capsule-40mg"],
}


def resolve_listing(market, name, strength, form):
    # Bangla digits, units and forms: "৫০০ মিগ্রা" -> "500mg", "ট্যাবলেট" -> "tablet".
    name, strength, form = ascii_units(name), ascii_units(strength), form_text(form)
    if has_bangla(name):
        return _resolve_bangla(market, name, strength, form)
    from .market import BASE
    base = brand_key(name, strength)
    urls = {}
    failure = None
    for query in dict.fromkeys([f"{base} {strength}", base]):
        try:
            for item in market.search(query):
                url = item["source_url"]
                title = item.get("title", "").casefold()
                # "D-Cap" and "d cap": compare the words, not the punctuation.
                plain = lambda t: " ".join(re.findall(r"[^\W_]+", t))
                if not title or (base and re.search(r"(?<!\w)" + re.escape(plain(base)) + r"(?!\w)", plain(title))):
                    urls[url] = title
            if urls:
                break
        except MarketUnavailable as exc:
            failure = exc
            break
    for path in KNOWN_LISTINGS.get(base, []):
        urls.setdefault(BASE + path, base)
    matches, successful_quotes, quote_failure = _quote_matches(market, urls, name, strength, form)
    return _decide(matches, successful_quotes, quote_failure or failure)


def _resolve_bangla(market, name, strength, form):
    """A brand typed in Bangla. Arogga's search understands Bangla and close
    English spellings, so both are tried; each listing must still pass
    exact_match (same-sounding brand, exact strength and form)."""
    base = brand_key(name, strength)
    failure = None
    matches, successful_quotes, tried = {}, 0, set()
    spelled = transliterate(base)
    # Brands are often spelled with x, c and -ium where Bangla has ক্স, ক and
    # -িয়াম: "ফেক্সো" -> "fexo", "সেকলো" -> "seclo", "এক্সিয়াম" -> "exium".
    english = re.sub(r"iy?a(?=m\b)", "iu", spelled.replace("ks", "x"))
    queries = [base, spelled, english, re.sub(r"k(?=[aoulr])", "c", english)]
    for query in dict.fromkeys(queries):
        try:
            urls = {item["source_url"]: "" for item in market.search(query)}
        except MarketUnavailable as exc:
            failure = exc
            continue
        urls = {u: t for u, t in urls.items() if u not in tried}
        tried.update(urls)
        found, ok, exc = _quote_matches(market, urls, name, strength, form)
        matches.update(found)
        successful_quotes += ok
        failure = exc or failure
        if matches:
            break
    return _decide(matches, successful_quotes, failure)


def _quote_matches(market, urls, name, strength, form):
    matches = {}
    successful_quotes = 0
    failure = None
    from concurrent.futures import ThreadPoolExecutor
    def read_candidate(url):
        try:
            return url, market.quote(url), None
        except MarketUnavailable as exc:
            return url, None, exc
    with ThreadPoolExecutor(max_workers=5) as workers:
        for url, result, exc in workers.map(read_candidate, list(urls)[:10]):
            if exc:
                failure = exc
                continue
            successful_quotes += 1
            if exact_match(name, strength, form, result):
                key = (result["product_id"], result["variant_id"])
                matches[key] = result.get("source_url", url)
    return matches, successful_quotes, failure


def _decide(matches, successful_quotes, failure):
    if len(matches) == 1:
        return next(iter(matches.values()))
    if successful_quotes == 0 and failure:
        raise failure
    # With no match, a page that could not be reached may have been the right
    # product: report the outage (retryable) instead of "no product exists".
    if not matches and isinstance(failure, MarketConnectionError):
        raise failure
    return None
