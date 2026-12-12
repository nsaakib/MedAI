"""Build backend/app/rx_brands.json, the brand-name list used to suggest names
for medicines read from a prescription photo.

    python backend/tools/build_rx_brands.py <medicine_clean.csv>

The CSV is the Bangladesh brand list (columns "brand name" and "generic").
Only brand name and generic name are kept; no prices or company data.
"""
import csv
import json
import sys
from pathlib import Path

OUT = Path(__file__).resolve().parents[1] / 'app' / 'rx_brands.json'


def main(source):
    seen = {}
    with open(source, encoding='utf-8') as f:
        for row in csv.DictReader(f):
            name = (row.get('brand name') or '').strip()
            generic = (row.get('generic') or '').strip()
            if name and len(name) <= 80:
                seen.setdefault(name.casefold(), [name, generic[:120]])
    rows = sorted(seen.values(), key=lambda r: r[0].casefold())
    OUT.write_text(json.dumps(rows, ensure_ascii=False, separators=(',', ':')), encoding='utf-8')
    print(f'{len(rows)} brands -> {OUT}')


if __name__ == '__main__':
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
