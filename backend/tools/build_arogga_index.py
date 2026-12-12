"""Save Arogga's public product list (from its sitemap) for browser-free price lookup.

    python backend/tools/build_arogga_index.py

Writes backend/app/arogga_products.json. Run it now and then (monthly is
enough); a running server also refreshes the list by itself every few days.
"""
import json
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from app import arogga_index  # noqa: E402


def main():
    items = arogga_index.fetch_all()
    arogga_index.FILE.write_text(json.dumps({'built': int(time.time()), 'products': items},
                                            separators=(',', ':')), encoding='utf-8')
    print(f'{len(items)} products -> {arogga_index.FILE}')


if __name__ == '__main__':
    main()
