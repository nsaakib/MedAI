import json
import time

import pytest

from app import arogga_index, discovery
from app.discovery import exact_match, unitless_mg
from app.market import MarketClient

PRODUCTS = [
    [8866, "gluvan-50-tablet-50mg"],
    [8867, "gluvan-plus-500-tablet-500mg-50mg"],
    [8868, "gluvan-plus-850-tablet-850mg-50mg"],
    [28290, "d-cap-40000-capsule-40000iu"],
    [28291, "d-cap-2000-capsule-2000iu"],
    [12474, "napa-500-tablet-500mg"],
    [12475, "napa-extra-tablet-500mg-65mg"],
]


@pytest.fixture
def index(tmp_path, monkeypatch):
    f = tmp_path / "products.json"
    f.write_text(json.dumps({"built": int(time.time()), "products": PRODUCTS}), encoding="utf-8")
    monkeypatch.setattr(arogga_index, "FILE", f)
    monkeypatch.setitem(arogga_index._state, "items", None)
    return f


def titles(query):
    return [x["title"] for x in arogga_index.search(query)]


def test_search_finds_the_brand_by_its_words_best_strength_first(index):
    assert titles("gluvan plus 50/850")[0] == "gluvan plus 850 tablet 850mg 50mg"
    assert titles("gluvan plus 500mg") == ["gluvan plus 500 tablet 500mg 50mg", "gluvan plus 850 tablet 850mg 50mg"]
    assert titles("d-cap 40,000 iu")[0] == "d cap 40000 capsule 40000iu"
    assert titles("napa 500")[0] == "napa 500 tablet 500mg"
    assert titles("gluvan") == ["gluvan 50 tablet 50mg"] + titles("gluvan plus")  # "gluvan" also prefixes "gluvan plus"
    assert titles("zzz") == [] and titles("") == []
    assert arogga_index.search("napa")[0]["source_url"] == "https://www.arogga.com/product/12474/napa-500-tablet-500mg"


def test_market_search_never_needs_the_browser_when_the_list_loads(index, monkeypatch):
    def no_browser(url):
        raise AssertionError("browser must not be used")
    monkeypatch.setattr(discovery, "rendered_search", no_browser)
    market = MarketClient()
    monkeypatch.setattr(market, "get", lambda url: "<html><body>drawn by JavaScript</body></html>")
    assert [x["title"] for x in market.search("d-cap 40000 iu")][0] == "d cap 40000 capsule 40000iu"
    assert market.search("not on arogga") == []


def test_stale_list_refreshes_in_the_background_and_keeps_working(index, monkeypatch):
    index.write_text(json.dumps({"built": 0, "products": PRODUCTS}), encoding="utf-8")
    fresh = PRODUCTS + [[99999, "newbrand-tablet-10mg"]]
    monkeypatch.setattr(arogga_index, "fetch_all", lambda: fresh)
    assert titles("napa")  # the saved list answers at once
    for _ in range(50):
        if titles("newbrand"):
            break
        time.sleep(0.05)
    assert titles("newbrand") == ["newbrand tablet 10mg"]


def test_combination_named_after_one_ingredient_and_unitless_strengths():
    gluvan = {"product_name": "Gluvan Plus 500", "strength": "500mg+50mg", "form": "Tablet", "units_per_pack": 10}
    assert exact_match("Gluvan Plus", "500mg+50mg", "Tab", gluvan)
    assert exact_match("Gluvan Plus", "50/500", "Tab", gluvan)       # doctor's shorthand, all mg
    assert not exact_match("Gluvan Plus", "50/850", "Tab", gluvan)   # numbers must be the same
    assert not exact_match("Gluvan", "500mg+50mg", "Tab", gluvan)    # never a different brand
    dcap = {"product_name": "D-Cap 40000", "strength": "40000IU", "form": "Capsule", "units_per_pack": 10}
    assert exact_match("D-Cap", "40,000 IU", "Cap", dcap)
    assert not exact_match("D-Cap", "40000", "Cap", dcap)            # IU listing: unit required
    assert unitless_mg("500/2.5", "2.5mg+500mg") == "2.5mg+500mg"
    assert unitless_mg("500/2.5", "5mg+500mg") is None
    assert unitless_mg("500mg", "500mg") is None
