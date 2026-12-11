"""Build app/pharmacies_bd.json from a Geofabrik Bangladesh extract.

    pip install osmium          (build machine only; not a server dependency)
    python tools/build_pharmacies.py path/to/bangladesh-latest.osm.pbf

The server then searches this file instead of calling a public Overpass server,
so the nearby search works on any host and does not depend on a third party.
Re-run every month or two to pick up new mapping. Data (c) OpenStreetMap
contributors, ODbL.
"""
import json
import re
import sys
from datetime import datetime, timezone
from pathlib import Path

import osmium

OUT = Path(__file__).resolve().parents[1] / 'app' / 'pharmacies_bd.json'
PHONE = re.compile(r'[+0-9 ()-]{5,40}')


def wanted(tags):
    return tags.get('amenity') == 'pharmacy' or tags.get('healthcare') == 'pharmacy'


def record(kind, ident, tags, lat, lon):
    phone = tags.get('contact:phone') or tags.get('phone')
    if phone and not PHONE.fullmatch(phone):
        phone = None
    address = ', '.join(tags[k] for k in ('addr:housenumber', 'addr:street', 'addr:suburb', 'addr:city') if tags.get(k))
    row = {'id': f'{kind}/{ident}', 'lat': round(lat, 6), 'lon': round(lon, 6)}
    for key, value in (('name', tags.get('name') or tags.get('name:en')), ('name_bn', tags.get('name:bn')),
                       ('address', address), ('hours', tags.get('opening_hours')), ('phone', phone)):
        if value:
            row[key] = value
    return row


class Collect(osmium.SimpleHandler):
    def __init__(self):
        super().__init__()
        self.rows = []

    def node(self, n):
        if wanted(n.tags) and n.location.valid():
            self.rows.append(record('node', n.id, dict(n.tags), n.location.lat, n.location.lon))

    def way(self, w):
        if not wanted(w.tags):
            return
        points = [(nd.lat, nd.lon) for nd in w.nodes if nd.location.valid()]
        if points:
            lat = sum(p[0] for p in points) / len(points)
            lon = sum(p[1] for p in points) / len(points)
            self.rows.append(record('way', w.id, dict(w.tags), lat, lon))


def main(source):
    handler = Collect()
    handler.apply_file(source, locations=True)
    rows = sorted(handler.rows, key=lambda r: (r['lat'], r['lon']))
    OUT.write_text(json.dumps({
        'source': 'OpenStreetMap contributors (ODbL), Geofabrik Bangladesh extract',
        'built': datetime.now(timezone.utc).isoformat(timespec='seconds'),
        'count': len(rows),
        'pharmacies': rows,
    }, ensure_ascii=False, separators=(',', ':')), encoding='utf-8')
    named = sum(1 for r in rows if r.get('name'))
    print(f'{len(rows)} pharmacies ({named} named) -> {OUT} ({OUT.stat().st_size // 1024} KB)')


if __name__ == '__main__':
    main(sys.argv[1])
