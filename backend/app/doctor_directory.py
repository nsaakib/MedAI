"""The one doctor directory, shared by the app's doctor list and the AI chat.

Edit or replace the JSON file on the server and both pick it up on the next
request, with no restart and no new APK. The listing is public directory
information from hospital websites (each row keeps its source_url), so the
endpoint needs no sign-in.
"""
import json
import os
import threading
from datetime import datetime, timezone
from pathlib import Path

_HERE = Path(__file__).parent
_lock = threading.Lock()
_cache = {'key': None, 'rows': [], 'updated': None}

REQUIRED = ('doctor_id', 'full_name', 'hospital_id', 'hospital_name', 'division', 'specialties', 'source_url')


def path():
    custom = os.getenv('MEDAI_DOCTOR_DIRECTORY', '').strip()
    if custom:
        return Path(custom)
    current = _HERE / 'assistant_current_directory.json'
    return current if current.is_file() else _HERE / 'assistant_doctors.json'


def validate(rows):
    if not isinstance(rows, list) or not rows:
        raise ValueError('The directory must be a non-empty JSON list.')
    for i, row in enumerate(rows):
        if not isinstance(row, dict):
            raise ValueError(f'Row {i + 1} is not an object.')
        missing = [k for k in REQUIRED if not str(row.get(k) or '').strip()]
        if missing:
            raise ValueError(f'Row {i + 1} is missing {", ".join(missing)}.')
        if not str(row['source_url']).startswith('https://'):
            raise ValueError(f'Row {i + 1} needs an https source_url.')
    return rows


def rows():
    """Current rows; a broken edit keeps serving the last good list."""
    file = path()
    stat = file.stat()
    key = (str(file), stat.st_mtime_ns, stat.st_size)
    with _lock:
        if _cache['key'] != key:
            try:
                data = validate(json.loads(file.read_text(encoding='utf-8')))
            except (ValueError, OSError):
                if _cache['rows']:
                    return _cache['rows']
                raise
            _cache.update(key=key, rows=data,
                          updated=datetime.fromtimestamp(stat.st_mtime, timezone.utc).isoformat(timespec='seconds'))
        return _cache['rows']


def register_doctor_directory(app):
    @app.get('/api/doctors')
    def doctors():
        data = rows()
        return {'updated': _cache['updated'], 'count': len(data), 'doctors': data}


# ---- Patient star ratings -------------------------------------------------
# One rating (1-5 stars) per account per doctor, changeable. The average is
# published only once MIN_RATINGS accounts have rated, so one person cannot
# set a doctor's score. No free-text reviews: those would need moderation.
MIN_RATINGS = 3


def listing_ids():
    return {f"{r['doctor_id']}:{r['hospital_id']}" for r in rows()}


def summary(db):
    out = {}
    for row in db.execute('SELECT doctor,COUNT(*) n,AVG(stars) a FROM doctor_ratings GROUP BY doctor'):
        out[row['doctor']] = {'count': row['n'],
                              'average': round(row['a'], 1) if row['n'] >= MIN_RATINGS else None}
    return out


def register_doctor_ratings(app, store, auth):
    from fastapi import Depends, HTTPException
    from pydantic import Field
    from .core import now
    from .schemas import Strict

    with store.db() as db:
        db.execute('CREATE TABLE IF NOT EXISTS doctor_ratings(doctor TEXT NOT NULL,user_id TEXT NOT NULL REFERENCES users(id),'
                   'stars INTEGER NOT NULL CHECK(stars BETWEEN 1 AND 5),updated INTEGER NOT NULL,PRIMARY KEY(doctor,user_id))')

    class Rating(Strict):
        doctor: str = Field(min_length=3, max_length=200)
        stars: int = Field(ge=0, le=5)   # 0 removes the rating

    @app.get('/api/doctors/ratings')
    def ratings():
        with store.db() as db:
            return {'minimum': MIN_RATINGS, 'ratings': summary(db)}

    @app.get('/api/doctors/ratings/mine')
    def my_ratings(user=Depends(auth)):
        with store.db() as db:
            return {'ratings': {r['doctor']: r['stars'] for r in db.execute(
                'SELECT doctor,stars FROM doctor_ratings WHERE user_id=?', (user['id'],))}}

    @app.post('/api/doctors/rating')
    def rate(body: Rating, user=Depends(auth)):
        if body.doctor not in listing_ids():
            raise HTTPException(404, 'Doctor not found in the directory')
        with store.db() as db:
            if body.stars == 0:
                db.execute('DELETE FROM doctor_ratings WHERE doctor=? AND user_id=?', (body.doctor, user['id']))
            else:
                db.execute('INSERT INTO doctor_ratings VALUES(?,?,?,?) ON CONFLICT(doctor,user_id) '
                           'DO UPDATE SET stars=excluded.stars,updated=excluded.updated',
                           (body.doctor, user['id'], body.stars, now()))
            store.audit(db, user['id'], 'doctor.rated', body.doctor)
            current = summary(db).get(body.doctor, {'count': 0, 'average': None})
        return {'doctor': body.doctor, 'mine': body.stars, **current}
