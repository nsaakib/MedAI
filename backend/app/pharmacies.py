import json
import math
import threading
from pathlib import Path

from fastapi import Depends, HTTPException
from pydantic import Field
from .schemas import Strict


class Nearby(Strict):
    latitude: float = Field(ge=-90, le=90, allow_inf_nan=False)
    longitude: float = Field(ge=-180, le=180, allow_inf_nan=False)
    radius_m: int = Field(default=3000, ge=500, le=10000)


def distance(a, b, c, d):
    p, q = math.radians(c - a), math.radians(d - b)
    h = (
        math.sin(p / 2) ** 2
        + math.cos(math.radians(a)) * math.cos(math.radians(c)) * math.sin(q / 2) ** 2
    )
    return round(6371000 * 2 * math.atan2(math.sqrt(h), math.sqrt(max(0, 1 - h))))


DATA = Path(__file__).with_name("pharmacies_bd.json")
_loaded = {"key": None, "rows": [], "built": None}
_lock = threading.Lock()


def load():
    """Bundled pharmacy list built from the OpenStreetMap Bangladesh extract
    (tools/build_pharmacies.py). Reloaded if the file is replaced."""
    stat = DATA.stat()
    key = (stat.st_mtime_ns, stat.st_size)
    with _lock:
        if _loaded["key"] != key:
            data = json.loads(DATA.read_text(encoding="utf-8"))
            _loaded.update(key=key, rows=data["pharmacies"], built=data.get("built"))
        return _loaded["rows"]


def search(rows, lat, lon, radius_m):
    # Cheap box filter first (1 degree latitude ~ 111 km), then exact distance.
    dlat = radius_m / 111000 + 0.001
    dlon = radius_m / (111000 * max(0.2, math.cos(math.radians(lat)))) + 0.001
    items = []
    for r in rows:
        if abs(r["lat"] - lat) > dlat or abs(r["lon"] - lon) > dlon:
            continue
        d = distance(lat, lon, r["lat"], r["lon"])
        if d > radius_m:
            continue
        kind, ident = r["id"].split("/", 1)
        items.append({
            "id": r["id"],
            "name": r.get("name") or r.get("name_bn") or "Pharmacy (name not mapped)",
            "latitude": r["lat"],
            "longitude": r["lon"],
            "distance_m": d,
            "address": r.get("address", ""),
            "opening_hours": r.get("hours"),
            "phone": r.get("phone"),
            "osm_url": f"https://www.openstreetmap.org/{kind}/{ident}",
        })
    return sorted(items, key=lambda i: i["distance_m"])[:50]


def register_pharmacies(app, auth):
    @app.post("/api/pharmacies/nearby")
    def nearby(body: Nearby, user=Depends(auth)):
        # Coordinates are intentionally not stored in patient records or audit events.
        try:
            rows = load()
        except (OSError, ValueError, KeyError):
            raise HTTPException(503, "Map search is unavailable. Try again or open Google Maps.")
        return {
            "items": search(rows, body.latitude, body.longitude, body.radius_m),
            "source": "OpenStreetMap contributors",
            "map_date": _loaded["built"],
            "radius_m": body.radius_m,
            "message": "Mapped locations, not medicine stock or pharmacist verification. Call before travelling.",
        }
