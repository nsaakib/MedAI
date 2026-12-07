"""Autopilot: gives a waiting request to the best ambulance by fixed rules.

Owner's design, 2026-12-06. Rules, not a language model: free, instant, explainable,
and no patient data leaves this server. Each partner chooses a mode:

- off:    people assign everything (the default).
- backup: if no operator acts within `wait` seconds, the autopilot assigns.
- full:   the autopilot assigns as soon as a request arrives.

The rules, in order: the exact category asked for (never a higher, dearer one), all
the equipment asked for, an available driver with a location fix from the last two
minutes, then the nearest by road (local OSRM, in km) or, without routing, by
straight line, which the log says. Within `max_km` only.

Some cases always go to a person: only a higher category is free, nothing suitable is
free or near enough, or two drivers in a row did not take it. Cancellations already
need the operator. Each decision is logged with its reason; the 90-day retention
deletes the log with the trip.
"""
from typing import Literal

from fastapi import Depends, HTTPException
from pydantic import BaseModel, ConfigDict

from .core import now
from .sos_dispatch import (event, fail, fleet_rows, ranked, reserve_vehicle, spare_vehicles,
                           upgrade_pool)
from .sos_route import pickup_table, routing_base

WAITS = (15, 30, 45, 60)
MAX_KMS = (5, 10, 15, 25)
DEFAULT = {'mode': 'off', 'wait': 30, 'max_km': 10}
ACTOR = 'autopilot'


class Settings(BaseModel):
    model_config = ConfigDict(extra='forbid')
    mode: Literal['off', 'backup', 'full']
    wait: Literal[15, 30, 45, 60] = 30
    max_km: Literal[5, 10, 15, 25] = 10


def settings(db, org):
    row = db.execute('SELECT mode,wait,max_km FROM sos_autopilot WHERE org_id=?', (org,)).fetchone()
    return dict(row) if row else dict(DEFAULT)


def write_log(db, store, key, org, data):
    db.execute('INSERT INTO sos_autopilot_log(request_id,org_id,created,payload) VALUES(?,?,?,?)',
               (key, org, now(), store.encrypt(data)))


def hand_to_people(db, store, row, reason, actor=ACTOR):
    db.execute('INSERT OR REPLACE INTO sos_autopilot_hold VALUES(?,?,?,?)', (row['id'], row['org_id'], reason, now()))
    event(db, actor, row['id'], 'autopilot_operator_took_over' if reason == 'operator' else 'autopilot_needs_human')
    write_log(db, store, row['id'], row['org_id'], {'kind': 'human', 'reason': reason})


def held(db, row):
    hold = db.execute('SELECT reason,org_id FROM sos_autopilot_hold WHERE request_id=?', (row['id'],)).fetchone()
    return hold['reason'] if hold and hold['org_id'] == row['org_id'] else None


def tried_before(db, key):
    """The autopilot already reserved for this request once: after a refusal it carries on at once."""
    return db.execute("SELECT 1 FROM sos_events WHERE target=? AND actor=? AND action='vehicle_reserved'",
                      (key, ACTOR)).fetchone() is not None


def acts_at(db, row, cfg):
    if cfg['mode'] == 'full' or tried_before(db, row['id']):
        return row['updated']
    return row['updated'] + cfg['wait']


def choices(db, store, row, need):
    """Suitable, located vehicles in the order the operator's board uses."""
    org = row['org_id']
    fleet = fleet_rows(db, store, org, need)
    fitting = ranked(fleet, need['equipment'], need.get('category'))
    spare = []
    if need.get('allow_reroute'):
        backlog = [store.decrypt(item['payload']) for item in db.execute(
            "SELECT payload FROM sos_requests WHERE org_id=? AND id<>? AND status='queued' AND deadline>? ORDER BY created,rowid",
            (org, row['id'], now()))]
        spare = spare_vehicles(fleet, backlog, fitting)
    located = [v for v in (spare or fitting)
               if v['location'] and (v['location'].get('accuracy') or 0) <= 150]
    return located, fleet


def pick(base, need, located):
    """The nearest vehicle by road where routing answers, else by straight line."""
    road = pickup_table(base, located, need) if base else {}
    scored = []
    for v in located:
        metres = road.get((v['id'], v['location_recorded']), (None,))[0]
        if metres is not None:
            scored.append((round(metres / 1000, 1), 'road', v))
        elif v['distance_km'] is not None:
            scored.append((round(v['distance_km'], 1), 'straight', v))
    scored.sort(key=lambda s: (s[0], s[2]['id']))
    return scored


def run_once(store, *, sandbox=False):
    """One pass over waiting requests. Returns the number of decisions made."""
    t = now()
    work = []
    decided = 0
    with store.db() as db:
        db.execute('BEGIN IMMEDIATE')
        rows = db.execute("""SELECT r.*,p.mode,p.wait,p.max_km FROM sos_requests r
            JOIN sos_autopilot p ON p.org_id=r.org_id
            WHERE r.status='queued' AND r.deadline>? AND p.mode<>'off' ORDER BY r.created,r.rowid""", (t,)).fetchall()
        for row in rows:
            cfg = {'mode': row['mode'], 'wait': row['wait'], 'max_km': row['max_km']}
            if held(db, row) or acts_at(db, row, cfg) > t:
                continue
            need = store.decrypt(row['payload'])
            refused = db.execute("SELECT COUNT(*) FROM sos_assignments WHERE request_id=? AND status IN ('rejected','timed_out')",
                                 (row['id'],)).fetchone()[0]
            if refused >= 2:
                hand_to_people(db, store, row, 'rejections'); decided += 1
                continue
            located, fleet = choices(db, store, row, need)
            if not located:
                upgrade = upgrade_pool(fleet, need['equipment'], need.get('category'))
                hand_to_people(db, store, row, 'upgrade' if upgrade else 'none'); decided += 1
                continue
            work.append((row['id'], row['org_id'], row['max_km'], need, located[:8]))
    base = routing_base(sandbox)
    for key, org, max_km, need, located in work:
        # A routing call never holds SQLite's write lock.
        scored = pick(base, need, located)
        with store.db() as db:
            db.execute('BEGIN IMMEDIATE')
            row = db.execute("SELECT * FROM sos_requests WHERE id=? AND org_id=? AND status='queued' AND deadline>?",
                             (key, org, now())).fetchone()
            if not row or held(db, row):
                continue
            if not scored or scored[0][0] > max_km:
                hand_to_people(db, store, row, 'too_far' if scored else 'none'); decided += 1
                continue
            km, basis, vehicle = scored[0]
            still, _ = choices(db, store, row, need)
            if vehicle['id'] not in {v['id'] for v in still}:
                continue  # changed meanwhile: decide again next pass
            try:
                reserve_vehicle(db, store, sandbox, org, key, need, vehicle['id'], ACTOR)
            except HTTPException:
                continue
            event(db, ACTOR, key, 'autopilot_assigned')
            write_log(db, store, key, org, {
                'kind': 'assigned', 'vehicle': vehicle['id'], 'km': km, 'basis': basis,
                'category': vehicle.get('category'), 'equipment': need['equipment'],
                'others': [{'vehicle': v['id'], 'km': k, 'basis': b} for k, b, v in scored[1:3]]})
            decided += 1
    return decided


def day_start(t):
    """Midnight in Bangladesh (UTC+6, no daylight saving)."""
    return t - (t + 6 * 3600) % 86400


def board_info(db, store, org, rows):
    cfg = settings(db, org)
    since = day_start(now())
    counts = {action: db.execute("""SELECT COUNT(*) FROM sos_events e JOIN sos_requests r ON r.id=e.target
            WHERE r.org_id=? AND e.action=? AND e.created>=?""", (org, action, since)).fetchone()[0]
              for action in ('autopilot_assigned', 'autopilot_needs_human')}
    per = {}
    for r in rows:
        log = [{'at': x['created'], **store.decrypt(x['payload'])} for x in db.execute(
            'SELECT created,payload FROM sos_autopilot_log WHERE request_id=? AND org_id=? ORDER BY id DESC LIMIT 6',
            (r['id'], org))]
        reason = held(db, r)
        info = {'held': reason, 'acts_at': None, 'log': log}
        if r['status'] == 'queued' and cfg['mode'] != 'off' and not reason:
            info['acts_at'] = acts_at(db, r, cfg)
        per[r['id']] = info
    return {**cfg, 'assigned_today': counts['autopilot_assigned'],
            'to_people_today': counts['autopilot_needs_human']}, per


def register_autopilot(app, store, auth, member, live):
    @app.get('/api/sos/operator/{org}/autopilot')
    def read(org: str, user=Depends(auth)):
        with store.db() as db:
            member(db, user['id'], org, 'operator')
            return settings(db, org)

    @app.put('/api/sos/operator/{org}/autopilot')
    def save(org: str, body: Settings, user=Depends(auth)):
        with store.db() as db:
            db.execute('BEGIN IMMEDIATE')
            member(db, user['id'], org, 'operator')
            before = settings(db, org)
            db.execute('INSERT OR REPLACE INTO sos_autopilot VALUES(?,?,?,?,?)',
                       (org, body.mode, body.wait, body.max_km, now()))
            if before['mode'] != body.mode:
                event(db, user['id'], org, 'autopilot.mode_' + body.mode)
            elif (before['wait'], before['max_km']) != (body.wait, body.max_km):
                event(db, user['id'], org, 'autopilot.rules_changed')
            return settings(db, org)

    @app.post('/api/sos/operator/{org}/requests/{key}/manual')
    def take_over(org: str, key: str, user=Depends(auth)):
        live()
        with store.db() as db:
            db.execute('BEGIN IMMEDIATE')
            member(db, user['id'], org, 'operator')
            row = db.execute("SELECT * FROM sos_requests WHERE id=? AND org_id=? AND status='queued'", (key, org)).fetchone()
            if not row:
                fail(409, 'Only a waiting request can be taken over')
            if not held(db, row):
                hand_to_people(db, store, row, 'operator', actor=user['id'])
            return {'held': 'operator'}
