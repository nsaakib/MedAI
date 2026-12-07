"""Partner-operated SOS. Safe default: no live requests unless explicitly enabled."""
import math
import os
import re
from collections import OrderedDict
from threading import Lock
from pathlib import Path
from typing import Literal
from urllib.parse import urlsplit

from fastapi import Depends, HTTPException, Query, Response
from fastapi.responses import FileResponse, JSONResponse
from pydantic import BaseModel, ConfigDict, Field

from .map_policy import map_config
from .core import now, uid
from .sos_route import pickup_table, provider_base, road_to_pickup, routing_base, search_pickup

SCHEMA = """
CREATE TABLE IF NOT EXISTS sos_must_change(
 user_id TEXT PRIMARY KEY REFERENCES users(id), created INTEGER NOT NULL);
CREATE TABLE IF NOT EXISTS sos_orgs(
 id TEXT PRIMARY KEY, verified INTEGER NOT NULL DEFAULT 0, payload BLOB NOT NULL);
CREATE TABLE IF NOT EXISTS sos_members(
 user_id TEXT NOT NULL REFERENCES users(id), org_id TEXT NOT NULL REFERENCES sos_orgs(id),
 role TEXT NOT NULL CHECK(role IN ('operator','driver')), verified INTEGER NOT NULL DEFAULT 0,
 last_seen INTEGER NOT NULL DEFAULT 0, payload BLOB NOT NULL,
 PRIMARY KEY(user_id,org_id,role));
CREATE TABLE IF NOT EXISTS sos_vehicles(
 id TEXT PRIMARY KEY, org_id TEXT NOT NULL REFERENCES sos_orgs(id),
 driver_id TEXT NOT NULL REFERENCES users(id), status TEXT NOT NULL, registration_hash TEXT NOT NULL UNIQUE, payload BLOB NOT NULL);
CREATE UNIQUE INDEX IF NOT EXISTS sos_vehicle_driver ON sos_vehicles(driver_id);
CREATE TABLE IF NOT EXISTS sos_requests(
 id TEXT PRIMARY KEY, patient_id TEXT NOT NULL REFERENCES users(id), request_key TEXT NOT NULL,
 org_id TEXT REFERENCES sos_orgs(id), status TEXT NOT NULL, created INTEGER NOT NULL, updated INTEGER NOT NULL,
 deadline INTEGER NOT NULL, payload BLOB NOT NULL, UNIQUE(patient_id,request_key));
CREATE UNIQUE INDEX IF NOT EXISTS sos_one_patient ON sos_requests(patient_id)
 WHERE status IN ('queued','awaiting_driver','dispatched','en_route','arrived','cancel_requested');
CREATE UNIQUE INDEX IF NOT EXISTS sos_one_active_patient ON sos_requests(patient_id)
 WHERE status IN ('queued','awaiting_driver','dispatched','en_route','arrived','onboard','cancel_requested');
CREATE INDEX IF NOT EXISTS sos_org_queue ON sos_requests(org_id,status,created);
CREATE TABLE IF NOT EXISTS sos_routing_reason(
 request_id TEXT PRIMARY KEY REFERENCES sos_requests(id), reason TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS sos_skipped_partners(
 request_id TEXT NOT NULL REFERENCES sos_requests(id), org_id TEXT NOT NULL REFERENCES sos_orgs(id),
 PRIMARY KEY(request_id,org_id));
CREATE TABLE IF NOT EXISTS sos_assignments(
 id TEXT PRIMARY KEY, request_id TEXT NOT NULL REFERENCES sos_requests(id),
 vehicle_id TEXT NOT NULL REFERENCES sos_vehicles(id), driver_id TEXT NOT NULL REFERENCES users(id),
 active INTEGER NOT NULL, status TEXT NOT NULL, created INTEGER NOT NULL, updated INTEGER NOT NULL);
CREATE UNIQUE INDEX IF NOT EXISTS sos_one_vehicle ON sos_assignments(vehicle_id) WHERE active=1;
CREATE UNIQUE INDEX IF NOT EXISTS sos_one_assignment ON sos_assignments(request_id) WHERE active=1;
CREATE INDEX IF NOT EXISTS sos_driver_queue ON sos_assignments(driver_id,active);
CREATE TABLE IF NOT EXISTS sos_gps(
 vehicle_id TEXT PRIMARY KEY REFERENCES sos_vehicles(id), recorded INTEGER NOT NULL, payload BLOB NOT NULL);
-- Rounded straight-line distance from the ambulance to the pickup at the moment of the offer.
-- The driver sees only this number before accepting, never the pickup itself.
CREATE TABLE IF NOT EXISTS sos_offer_hint(
 id TEXT PRIMARY KEY REFERENCES sos_assignments(id), km REAL);
CREATE TABLE IF NOT EXISTS sos_events(
 id INTEGER PRIMARY KEY, target TEXT NOT NULL, actor TEXT NOT NULL, action TEXT NOT NULL, created INTEGER NOT NULL);
CREATE INDEX IF NOT EXISTS sos_event_target ON sos_events(target,id);
CREATE TABLE IF NOT EXISTS sos_outbox(
 id TEXT PRIMARY KEY REFERENCES sos_assignments(id), state TEXT NOT NULL,
 tries INTEGER NOT NULL, ready INTEGER NOT NULL, lease TEXT, payload BLOB NOT NULL);
CREATE TABLE IF NOT EXISTS sos_vehicle_signal(vehicle_id TEXT PRIMARY KEY, at INTEGER NOT NULL);
CREATE TABLE IF NOT EXISTS sos_push_vapid(id INTEGER PRIMARY KEY CHECK(id=1), payload BLOB NOT NULL);
CREATE TABLE IF NOT EXISTS sos_push_subs(
 id TEXT PRIMARY KEY, user_id TEXT NOT NULL, org_id TEXT NOT NULL, payload BLOB NOT NULL, created INTEGER NOT NULL);
CREATE INDEX IF NOT EXISTS sos_push_user ON sos_push_subs(user_id,org_id);
CREATE TABLE IF NOT EXISTS sos_push_jobs(
 id TEXT PRIMARY KEY REFERENCES sos_assignments(id), state TEXT NOT NULL, tries INTEGER NOT NULL, ready INTEGER NOT NULL);
-- Autopilot (owner's design, 2026-12-06). Rules, not a language model; off by default.
CREATE TABLE IF NOT EXISTS sos_autopilot(
 org_id TEXT PRIMARY KEY REFERENCES sos_orgs(id), mode TEXT NOT NULL CHECK(mode IN ('off','backup','full')),
 wait INTEGER NOT NULL, max_km INTEGER NOT NULL, updated INTEGER NOT NULL);
-- A request the autopilot leaves to people: the operator took it over, or a case only a person decides.
CREATE TABLE IF NOT EXISTS sos_autopilot_hold(
 request_id TEXT PRIMARY KEY REFERENCES sos_requests(id), org_id TEXT NOT NULL, reason TEXT NOT NULL, created INTEGER NOT NULL);
CREATE TABLE IF NOT EXISTS sos_autopilot_log(
 id INTEGER PRIMARY KEY, request_id TEXT NOT NULL REFERENCES sos_requests(id), org_id TEXT NOT NULL,
 created INTEGER NOT NULL, payload BLOB NOT NULL);
CREATE INDEX IF NOT EXISTS sos_autopilot_log_request ON sos_autopilot_log(request_id,id);
CREATE TRIGGER IF NOT EXISTS sos_signal_on_insert AFTER INSERT ON sos_vehicles
 BEGIN INSERT OR REPLACE INTO sos_vehicle_signal VALUES(NEW.id, CAST(strftime('%s','now') AS INTEGER)); END;
CREATE TRIGGER IF NOT EXISTS sos_signal_on_available AFTER UPDATE OF status ON sos_vehicles
 WHEN NEW.status='available' AND OLD.status<>'available'
 BEGIN INSERT OR REPLACE INTO sos_vehicle_signal VALUES(NEW.id, CAST(strftime('%s','now') AS INTEGER)); END;
"""
ACTIVE = "('queued','awaiting_driver','dispatched','en_route','arrived','onboard','cancel_requested')"
WEB = Path(__file__).with_name('sos_web')
EQUIPMENT = {'oxygen', 'stretcher', 'monitor', 'ventilator', 'neonatal'}
FLEET = {'available','offline','out_of_service','busy'}
MAX_LIVE_ACCURACY_M = 200
MAX_SPEED_MPS = 150/3.6
PHONE = re.compile(r'^(?:\+?88)?01[3-9][0-9]{8}$')


class Strict(BaseModel):
    model_config = ConfigDict(extra='forbid', allow_inf_nan=False)


class Point(Strict):
    lat: float = Field(ge=-90, le=90)
    lng: float = Field(ge=-180, le=180)
    accuracy: float | None = Field(default=None, ge=0, le=20000)


class DriverFix(Point):
    observed_at: int | None = Field(default=None, ge=0)


class ServiceSearch(Point):
    equipment: list[Literal['oxygen','stretcher','monitor','ventilator','neonatal']] = Field(default_factory=list,max_length=5)
    category: Literal['basic','advanced','neonatal'] | None = None


class Destination(Strict):
    name: str = Field(min_length=1, max_length=220, pattern=r'\S')
    pin: Point | None = None
    hospital_id: str | None = Field(default=None, min_length=1, max_length=80)
    address: str = Field(default='', max_length=220)


class PickupSearch(Strict):
    address: str = Field(min_length=3,max_length=220,pattern=r'\S')


def sos_tiles(sandbox):
    tiles=map_config()
    if sandbox and not tiles['tiles']:
        return {'tiles':'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                'attribution':'© OpenStreetMap contributors'}
    return tiles


class Intake(ServiceSearch):
    request_key: str = Field(min_length=16, max_length=80, pattern=r'^[a-zA-Z0-9_-]+$')
    phone: str = Field(max_length=20)
    address: str = Field(default='', max_length=220)
    note: str = Field(default='', max_length=350)
    emergency: Literal['accident','unconscious','breathing','chest_pain','injury','other'] | None = None
    consent: Literal[True]
    allow_reroute: bool = False
    destination: Destination | None = None


class Assign(Strict):
    vehicle_id: str | None = Field(default=None,min_length=1,max_length=80)
    # A higher category than requested is only reserved when the operator confirms it.
    upgrade: bool = False


class Action(Strict):
    action: Literal['accept','reject','en_route','arrived','onboard','complete']
    reason: str = Field(default='', max_length=200)


class Duty(Strict):
    on: bool


class Availability(Strict):
    status: Literal['available','offline','out_of_service','busy']


def init(store):
    with store.db() as db:
        db.executescript(SCHEMA)


def config_int(name, default, lower, upper):
    try:
        return max(lower,min(upper,int(os.environ.get(name, str(default)))))
    except ValueError:
        return default


def driver_wait():
    return config_int('MEDAI_SOS_DRIVER_TIMEOUT',90,30,600)


def operator_wait():
    return config_int('MEDAI_SOS_OPERATOR_TIMEOUT',90,30,180)


def signal_timeout():
    # An "available" ambulance whose driver sent nothing for this long is taken offline.
    return config_int('MEDAI_SOS_SIGNAL_TIMEOUT',600,120,3600)


def touch_signal(db, vehicle_id):
    db.execute('INSERT OR REPLACE INTO sos_vehicle_signal VALUES(?,?)',(vehicle_id,now()))


def stale_vehicles_offline(db):
    """Never keep showing an unmanned ambulance as available. Runs inside a write transaction."""
    t=now()
    # Vehicles from before this rule start their grace period now.
    db.execute('INSERT OR IGNORE INTO sos_vehicle_signal SELECT id,? FROM sos_vehicles',(t,))
    for row in db.execute("""SELECT v.id FROM sos_vehicles v JOIN sos_vehicle_signal s ON s.vehicle_id=v.id
            WHERE v.status='available' AND s.at<=?""",(t-signal_timeout(),)).fetchall():
        db.execute("UPDATE sos_vehicles SET status='offline' WHERE id=? AND status='available'",(row['id'],))
        event(db,'system',row['id'],'fleet.auto_offline_no_signal')


def secure_origin():
    try:
        base = urlsplit(os.getenv('MEDAI_SOS_PUBLIC_BASE_URL',''))
        return (base.scheme == 'https' and bool(base.hostname)
                and not (base.username or base.password or base.query or base.fragment)
                and base.path in ('','/'))
    except ValueError:
        return False


def enabled():
    return os.getenv('MEDAI_SOS_ENABLED') == '1' and secure_origin()


def event(db, actor, target, action):
    db.execute('INSERT INTO sos_events(target,actor,action,created) VALUES(?,?,?,?)',
               (target,actor,action,now()))


RETENTION_DAYS = 90  # Owner's decision 2026-12-06.


def purge_old_trips(db, at=None):
    """Delete trips that ended more than 90 days ago, with everything linked to them.

    A live GPS fix is already removed when the trip ends (release) and after 3 minutes
    without a signal. Driver duty and location events go after 90 days too.
    Returns the number of trips deleted.
    """
    cutoff=(at or now())-RETENTION_DAYS*86400
    old=[r['id'] for r in db.execute(
        f'SELECT id FROM sos_requests WHERE updated<? AND status NOT IN {ACTIVE}',(cutoff,))]
    for i in range(0,len(old),200):
        part=old[i:i+200]
        marks=','.join('?'*len(part))
        attempts=f'SELECT id FROM sos_assignments WHERE request_id IN ({marks})'
        for table in ('sos_offer_hint','sos_outbox','sos_push_jobs'):
            db.execute(f'DELETE FROM {table} WHERE id IN ({attempts})',part)
        for table in ('sos_assignments','sos_routing_reason','sos_skipped_partners','sos_autopilot_hold','sos_autopilot_log'):
            db.execute(f'DELETE FROM {table} WHERE request_id IN ({marks})',part)
        db.execute(f'DELETE FROM sos_events WHERE target IN ({marks})',part)
        db.execute(f'DELETE FROM sos_requests WHERE id IN ({marks})',part)
    db.execute("""DELETE FROM sos_events WHERE created<? AND
                  (action LIKE 'fleet.%' OR action LIKE 'driver.availability%')""",(cutoff,))
    return len(old)


def after_own_trip(db, vehicle_id):
    """True when the vehicle is busy because its last trip was completed, not because an operator set it."""
    trip=db.execute("SELECT updated FROM sos_assignments WHERE vehicle_id=? AND status='completed' ORDER BY updated DESC LIMIT 1",(vehicle_id,)).fetchone()
    if not trip: return False
    operator_change=db.execute("SELECT created FROM sos_events WHERE target=? AND action LIKE 'fleet.%' ORDER BY id DESC LIMIT 1",(vehicle_id,)).fetchone()
    return operator_change is None or operator_change['created']<=trip['updated']


def distance(a,b):
    phi, psi = map(math.radians,(a['lat'],b['lat']))
    x = math.sin((psi-phi)/2)**2 + math.cos(phi)*math.cos(psi)*math.sin(math.radians(b['lng']-a['lng'])/2)**2
    return round(6371*2*math.asin(math.sqrt(min(x,1))),2)


def expire(db, store, allow_new_partner=False):
    stale_vehicles_offline(db)
    t=now()
    for r in db.execute("SELECT * FROM sos_requests WHERE status IN ('queued','awaiting_driver') AND deadline <= ?",(t,)).fetchall():
        key=r['id']
        if r['status']=='queued':
            if reroute(db, store, r, 'operator_timeout', exclude_partner=True, allow_new_partner=allow_new_partner):
                continue
            db.execute("UPDATE sos_requests SET status='no_coverage',updated=? WHERE id=?",(t,key))
            event(db,'system',key,'operator_timeout')
            continue
        release(db,key,'timed_out','offline')
        if reroute(db, store, r, 'driver_timeout', allow_new_partner=allow_new_partner):
            continue
        db.execute("UPDATE sos_requests SET status='queued',deadline=?,updated=? WHERE id=?",(t+operator_wait(),t,key))
        event(db,'system',key,'driver_timeout')


def release(db, request_id, status, fleet='available'):
    row=db.execute('SELECT * FROM sos_assignments WHERE request_id=? AND active=1',(request_id,)).fetchone()
    if row:
        db.execute('UPDATE sos_assignments SET active=0,status=?,updated=? WHERE id=?',(status,now(),row['id']))
        db.execute('UPDATE sos_vehicles SET status=? WHERE id=?',(fleet,row['vehicle_id']))
        db.execute('DELETE FROM sos_gps WHERE vehicle_id=?',(row['vehicle_id'],))
        db.execute("UPDATE sos_outbox SET state='cancelled' WHERE id=? AND state IN ('queued','leased')",(row['id'],))


def org_info(store, row):
    obj=store.decrypt(row['payload'])
    return {'id':row['id'], **{k:obj.get(k) for k in ('name','address','phone','lat','lng')}}


def fleet_rows(db, store, org_id, patient=None):
    rows=db.execute("""
        SELECT v.*,m.payload AS driver_payload,g.recorded,g.payload AS gps,s.at AS signal,
          (SELECT action FROM sos_events e WHERE e.target=v.id AND e.action LIKE 'fleet.%' ORDER BY e.id DESC LIMIT 1) AS fleet_event
        FROM sos_vehicles v JOIN sos_members m ON m.org_id=v.org_id AND m.user_id=v.driver_id AND m.role='driver'
        LEFT JOIN sos_gps g ON g.vehicle_id=v.id
        LEFT JOIN sos_vehicle_signal s ON s.vehicle_id=v.id
        WHERE v.org_id=? AND m.verified=1
      """,(org_id,)).fetchall()
    result=[]
    for row in rows:
        status=row['status']
        # Read paths apply the no-signal rule too, before expire() records it.
        stale=status=='available' and row['signal'] is not None and now()-row['signal']>=signal_timeout()
        if stale: status='offline'
        obj=store.decrypt(row['payload'])
        fresh=row['recorded'] is not None and now()-row['recorded']<=120
        gps=store.decrypt(row['gps']) if fresh else None
        distance_km=distance(patient,gps) if patient and gps else None
        result.append({'id':row['id'],'status':status,'driver_id':row['driver_id'],
                       'driver':store.decrypt(row['driver_payload']), **obj,
                       'location':gps, 'location_recorded':row['recorded'], 'distance_km':distance_km,
                       'last_signal':row['signal'],
                       'auto_offline':stale or (status=='offline' and row['fleet_event']=='fleet.auto_offline_no_signal'),
                       'eta_min':None})
    return result


def suitable(vehicle, equipment, category=None):
    return set(equipment) <= set(vehicle.get('equipment',[])) and (
        category is None or vehicle.get('category') == category
    )


def ranked(fleet, equipment, category=None):
    want=set(equipment)
    pool=[v for v in fleet if v['status']=='available' and suitable(v, want, category)]
    # Equipment is a hard requirement. A located, suitable vehicle precedes one
    # without a fresh fix. Distance is not advertised as road time.
    return sorted(pool,key=lambda v:(v['distance_km'] is None,
                                      (v['distance_km'] or 0) +
                                      ((v.get('location') or {}).get('accuracy') or 0)/1000,
                                      len(set(v.get('equipment',[]))-want),v['id']))


# A request may be served by a higher category only with the operator's confirmation,
# because it can cost the patient more. Neonatal and Advanced requests stay exact.
UPGRADES = {'basic': 'advanced'}


def upgrade_pool(fleet, equipment, category):
    higher=UPGRADES.get(category)
    return ranked(fleet,equipment,higher) if higher else []


def nearby(db, store, point, equipment, category=None):
    orgs=db.execute("""
        SELECT o.* FROM sos_orgs o WHERE o.verified=1 AND (EXISTS (
          SELECT 1 FROM sos_members m WHERE m.org_id=o.id AND m.role='operator'
          AND m.verified=1 AND m.last_seen>?)
          -- With the autopilot on, the partner is staffed even when no operator is online.
          OR EXISTS (SELECT 1 FROM sos_autopilot p WHERE p.org_id=o.id AND p.mode<>'off'))
        """,(now()-90,)).fetchall()
    result=[]
    radius=config_int('MEDAI_SOS_RADIUS_KM',25,1,150)
    for org in orgs:
        o=org_info(store,org)
        km=distance(point,o)
        if km>radius: continue
        fleet = fleet_rows(db,store,org['id'],point)
        pool = ranked(fleet,equipment,category)
        # Account for queued requests against the vehicles they can use. This
        # is an estimate; reservation itself is always atomic.
        queued = db.execute("SELECT payload FROM sos_requests WHERE org_id=? AND status='queued' AND deadline>? ORDER BY created,rowid",
                            (org['id'],now())).fetchall()
        backlog = [store.decrypt(item['payload']) for item in queued]
        remaining = spare_vehicles(fleet,backlog,pool)
        result.append({**o,'distance_km':km,'reported_available':len(pool),
                       'upgrade_available':len(upgrade_pool(fleet,equipment,category)),
                       'dispatch_slots':len(remaining),'queued_count':len(queued),
                       'fresh_dispatch_distance_km':remaining[0]['distance_km'] if remaining else None,
                       'compatible_fleet':sum(suitable(v,equipment,category) for v in fleet),
                       'fresh_vehicle_distance_km':pool[0]['distance_km'] if pool else None,
                       'eta_min':None})
    return sorted(result,key=lambda r: (
        not r['reported_available'],r['fresh_vehicle_distance_km'] is None,
        r['fresh_vehicle_distance_km'] if r['fresh_vehicle_distance_km'] is not None else r['distance_km'],
        r['distance_km'],r['id']))


# SOS matching v2: keep one currently authorized partner per request.
def spare_vehicles(fleet, backlog, suitable_pool):
    """Find vehicles that can serve this request without displacing older work."""
    # Each queue entry can claim one vehicle. An augmenting path can move a
    # flexible request to a Basic vehicle to keep a scarce Advanced one free.
    options = [[v['id'] for v in ranked(fleet,n['equipment'],n.get('category'))] for n in backlog]
    claims = {}

    def fit(root, owners, forbidden=None):
        queue = [root]
        seen_requests = {root}
        incoming, via = {}, {}
        for idx in queue:
            for vid in options[idx]:
                if vid == forbidden or vid in incoming:
                    continue
                incoming[vid] = idx
                if vid not in owners:
                    while True:
                        req = incoming[vid]
                        owners[vid] = req
                        if req == root:
                            return True
                        vid = via[req]
                req = owners[vid]
                if req not in seen_requests:
                    seen_requests.add(req)
                    via[req] = vid
                    queue.append(req)
        return False

    for idx in range(len(options)):
        fit(idx,claims)
    result = []
    for v in suitable_pool:
        vid = v['id']
        if vid not in claims:
            result.append(v)
            continue
        proposed = claims.copy()
        owner = proposed.pop(vid)
        if fit(owner,proposed,forbidden=vid):
            result.append(v)
    return result


def coverage(db, store, payload, *, exclude=(), capacity=True):
    partners = nearby(db, store, payload, payload['equipment'], payload.get('category'))
    candidates = [p for p in partners if p['id'] not in exclude]
    usable = [p for p in candidates if p['dispatch_slots' if capacity else 'reported_available']]
    if usable:
        # Preserve proximity, but treat partners within a 5 km band as similar.
        # Prefer spare matching capacity / lower queue pressure within that band.
        def key(p):
            km = p['fresh_dispatch_distance_km' if capacity else 'fresh_vehicle_distance_km']
            km = p['distance_km'] if km is None else km
            return (int(km / 5), p['queued_count'] / p['reported_available'],
                    -p['dispatch_slots'], km, p['id'])
        return min(usable, key=key)['id'], None
    upgradable = [p for p in candidates if p['upgrade_available']]
    if upgradable:
        # Only a higher category is free: send it to the nearest such partner, whose
        # operator must confirm the upgrade (and the fare) with the patient.
        return min(upgradable, key=lambda p: (p['distance_km'], p['id']))['id'], None
    if not candidates:
        return None, 'partners_exhausted' if exclude else 'no_staffed_partner'
    if not any(p['compatible_fleet'] for p in candidates):
        return None, 'equipment_or_category_unavailable'
    return None, 'matching_vehicles_busy'


def set_routing_reason(db, request_id, reason):
    if reason:
        db.execute('INSERT OR REPLACE INTO sos_routing_reason VALUES(?,?)', (request_id,reason))
    else:
        db.execute('DELETE FROM sos_routing_reason WHERE request_id=?', (request_id,))


def reroute(db, store, row, reason, *, exclude_partner=False, allow_new_partner=True):
    """Must run inside the same write transaction as release/decline."""
    key, t = row['id'], now()
    payload = store.decrypt(row['payload'])
    if not payload.get('allow_reroute'):
        return False
    if exclude_partner and row['org_id']:
        db.execute('INSERT OR IGNORE INTO sos_skipped_partners VALUES(?,?)', (key,row['org_id']))
    event(db, 'system', key, reason)
    advanced = db.execute("""SELECT count(*) FROM sos_events
          WHERE target=? AND action IN ('partner_rerouted','same_partner_requeued')""", (key,)).fetchone()[0]
    org, why = None, 'partners_exhausted'
    remaining = row['created'] + config_int('MEDAI_SOS_MATCH_BUDGET',260,90,1800) - t
    if allow_new_partner and advanced < config_int('MEDAI_SOS_MAX_REROUTES',3,0,10) and remaining >= 15:
        excluded = [x[0] for x in db.execute('SELECT org_id FROM sos_skipped_partners WHERE request_id=?',(key,))]
        org, why = coverage(db, store, payload, exclude=excluded)
    if org:
        if org != row['org_id']:
            # Do not share one partner's private driver note with the next partner.
            payload.pop('last_driver_reason',None)
        db.execute("""UPDATE sos_requests SET org_id=?,status='queued',deadline=?,updated=?,payload=? WHERE id=?""",
                   (org,t+min(operator_wait(),remaining),t,store.encrypt(payload),key))
        set_routing_reason(db,key,None)
        event(db,'system',key,'partner_rerouted' if org != row['org_id'] else 'same_partner_requeued')
    else:
        db.execute("""UPDATE sos_requests SET org_id=NULL,status='no_coverage',deadline=?,updated=? WHERE id=?""",
                   (t,t,key))
        set_routing_reason(db,key,why or 'partners_exhausted')
        event(db,'system',key,'no_coverage')
    return True


def reserve_vehicle(db, store, sandbox, org, key, need, vehicle_id, actor):
    """Reserve one ambulance for a waiting request and alert its driver.

    The single path for the operator's approval and the autopilot. Runs inside the
    caller's write transaction, after the caller has checked the choice."""
    v=db.execute('SELECT * FROM sos_vehicles WHERE id=?',(vehicle_id,)).fetchone()
    if db.execute('SELECT 1 FROM sos_assignments WHERE vehicle_id=? AND active=1',(vehicle_id,)).fetchone():
        fail(409,'Ambulance is not available')
    attempt=uid()
    db.execute('INSERT INTO sos_assignments VALUES(?,?,?,?,?,?,?,?)',
               (attempt,key,v['id'],v['driver_id'],1,'reserved',now(),now()))
    db.execute("UPDATE sos_vehicles SET status='reserved' WHERE id=?",(v['id'],))
    fix=db.execute('SELECT recorded,payload FROM sos_gps WHERE vehicle_id=?',(v['id'],)).fetchone()
    km=None
    if fix and now()-fix['recorded']<=120:
        # Rounded to 0.5 km so the offer hints at the distance without revealing the pickup.
        km=max(0.5,round(distance(need,store.decrypt(fix['payload']))*2)/2)
    db.execute('INSERT OR REPLACE INTO sos_offer_hint VALUES(?,?)',(attempt,km))
    db.execute('DELETE FROM sos_gps WHERE vehicle_id=?',(v['id'],))
    db.execute("UPDATE sos_requests SET status='awaiting_driver',deadline=?,updated=? WHERE id=?",(now()+driver_wait(),now(),key))
    driver=db.execute("SELECT payload FROM sos_members WHERE org_id=? AND user_id=? AND role='driver'",(org,v['driver_id'])).fetchone()
    phone=store.decrypt(driver['payload'])['phone']
    gateway_ready=not sandbox and bool(os.getenv('MEDAI_SOS_SMS_URL') and os.getenv('MEDAI_SOS_SMS_TOKEN'))
    db.execute('INSERT INTO sos_outbox VALUES(?,?,?,?,?,?)',(attempt,'queued' if gateway_ready else 'manual',0,now(),None,store.encrypt({'to':phone})))
    # Free Web Push to the driver's phone; the background worker sends it.
    db.execute('INSERT INTO sos_push_jobs VALUES(?,?,?,?)',(attempt,'queued',0,now()))
    event(db,actor,key,'vehicle_reserved')
    return attempt


def fail(code,text):
    raise HTTPException(code,text)


def register_sos(app, store, auth):
    init(store)
    # Care recovery: sandbox only exists in the loopback test runner.
    from .partner_signup import register_partner_signup
    register_partner_signup(app, store, auth)
    from .partner_fleet import register_partner_fleet
    register_partner_fleet(app, store, auth)
    sandbox = app.state.sos_sandbox
    def intake_enabled():
        return sandbox or enabled()

    @app.middleware('http')
    async def protect_dispatch(request, next_):
        path=request.url.path
        protected=path.startswith('/api/sos/') or path.startswith('/sos/')
        sandbox_hosts = {'localhost:8001','127.0.0.1:8001','localhost:18000','127.0.0.1:18000','localhost:8000','127.0.0.1:8000'}
        if sandbox and secure_origin() and request.url.scheme == 'https':
            sandbox_hosts.add(urlsplit(os.environ['MEDAI_SOS_PUBLIC_BASE_URL']).netloc.lower())
        if sandbox and request.headers.get('host','').lower() not in sandbox_hosts:
            return JSONResponse({'detail':'Local sandbox only.'},status_code=403)
        if not sandbox and protected and secure_origin() and request.url.scheme != 'https':
            return JSONResponse({'detail':'Dispatch requires a secure connection.'},status_code=403,
                headers={'Cache-Control':'no-store'})
        return await next_(request)

    def live():
        if not intake_enabled():
            fail(503,'Med.ai partner dispatch is not enabled. For an emergency in Bangladesh, use 999.')

    def member(db,user,org,role):
        if not db.execute("""SELECT 1 FROM sos_members m JOIN sos_orgs o ON m.org_id=o.id
            WHERE m.user_id=? AND m.org_id=? AND m.role=? AND m.verified=1 AND o.verified=1""",
            (user,org,role)).fetchone():
            fail(404,'No authorized dispatch record')
        # A driver given a one-time password must choose their own before any dispatch work.
        if role=='driver' and db.execute('SELECT 1 FROM sos_must_change WHERE user_id=?',(user,)).fetchone():
            fail(403,'Set a new password before using the driver workspace.')

    def detail(db,r,mode):
        data=store.decrypt(r['payload'])
        org=db.execute('SELECT * FROM sos_orgs WHERE id=?',(r['org_id'],)).fetchone()
        a=db.execute("""SELECT a.*,v.payload AS vehicle_payload,v.org_id FROM sos_assignments a
                        JOIN sos_vehicles v ON v.id=a.vehicle_id WHERE a.request_id=? AND a.active=1""",
                         (r['id'],)).fetchone()
        result={k:r[k] for k in ('id','status','created','updated','deadline')}
        result.update(org=org_info(store,org) if org else None, eta_min=None, seen_at=None)
        if r['org_id']:
            # Only an operator of the center now holding the request counts.
            seen=db.execute("""SELECT MIN(e.created) FROM sos_events e JOIN sos_members m
                ON m.user_id=e.actor AND m.org_id=? AND m.role='operator'
                WHERE e.target=? AND e.action='operator_seen'""",(r['org_id'],r['id'])).fetchone()[0]
            result['seen_at']=seen
        if mode!='patient': result['patient']=data
        else: result['pickup']={k:data[k] for k in ('lat','lng','accuracy','address') if k in data}
        if data.get('destination'):
            result['destination']=data['destination']
        if mode=='patient' and r['status']=='no_coverage':
            reason=db.execute('SELECT reason FROM sos_routing_reason WHERE request_id=?',(r['id'],)).fetchone()
            result['reason']=reason['reason'] if reason else None
        if mode=='patient' and r['status']=='queued':
            result['rerouted']=bool(db.execute("SELECT 1 FROM sos_events WHERE target=? AND action='partner_rerouted'",(r['id'],)).fetchone())
        if a:
            vehicle=store.decrypt(a['vehicle_payload'])
            driver=db.execute("SELECT payload FROM sos_members WHERE user_id=? AND org_id=? AND role='driver'",
                              (a['driver_id'],a['org_id'])).fetchone()
            gps=db.execute('SELECT * FROM sos_gps WHERE vehicle_id=?',(a['vehicle_id'],)).fetchone()
            result['assignment']={'id':a['id'],'ambulance_id':a['vehicle_id'],'state':a['status'],
                    'category':vehicle.get('category'),
                    'location':store.decrypt(gps['payload']) if gps and gps['recorded']>=a['created'] and now()-gps['recorded']<=35 and a['status']!='reserved' else None,
                    'location_recorded':gps['recorded'] if gps and gps['recorded']>=a['created'] and a['status']!='reserved' else None,
                    'driver':store.decrypt(driver['payload']) if driver and (mode!='patient' or a['status']!='reserved') else None}
            if mode=='operator':
                sms=db.execute('SELECT state,tries FROM sos_outbox WHERE id=?',(a['id'],)).fetchone()
                result['assignment']['sms']=dict(sms) if sms else None
                push=db.execute('SELECT state FROM sos_push_jobs WHERE id=?',(a['id'],)).fetchone()
                result['assignment']['push']=push['state'] if push else None
        if mode=='operator':
            result['history']=[dict(row) for row in db.execute(
                "SELECT action,created FROM sos_events WHERE target=? AND action!='driver.location' ORDER BY id DESC LIMIT 12",
                (r['id'],))]
        return result

    from .sos_autopilot import register_autopilot
    register_autopilot(app, store, auth, member, live)

    @app.get('/sos/portal', include_in_schema=False)
    def portal():
        tiles=sos_tiles(sandbox)['tiles']
        host=urlsplit(tiles).netloc if tiles else ''
        origins=f' https://{host}' if re.fullmatch(r'[a-zA-Z0-9.:-]+', host) else ''
        return FileResponse(WEB/'portal.html',headers={
            'Content-Security-Policy':f"default-src 'self'; script-src 'self'; style-src 'self'; img-src 'self' blob:{origins}; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'",
            'Referrer-Policy':'strict-origin-when-cross-origin',
        })

    @app.get('/sos/portal.js',include_in_schema=False)
    def javascript():
        return FileResponse(WEB/'portal.js', media_type='text/javascript')

    @app.get('/sos/portal-sw.js',include_in_schema=False)
    def service_worker():
        # Served from /sos/ so its scope covers only the partner portal.
        return FileResponse(WEB/'portal-sw.js', media_type='text/javascript', headers={'Cache-Control':'no-cache'})

    @app.get('/sos/portal.css',include_in_schema=False)
    def css():
        return FileResponse(WEB/'portal.css', media_type='text/css')

    @app.get('/sos/privacy',include_in_schema=False)
    def privacy():
        return FileResponse(WEB/'privacy.html',headers={
            'Content-Security-Policy':"default-src 'none'; style-src 'self'; font-src 'self'; frame-ancestors 'none'; base-uri 'none'"})

    @app.get('/sos/privacy.css',include_in_schema=False)
    def privacy_css():
        return FileResponse(WEB/'privacy.css', media_type='text/css')

    FONTS={'Inter.ttf','NotoSansBengali.ttf'}

    @app.get('/sos/fonts/{name}',include_in_schema=False)
    def font(name:str):
        if name not in FONTS: fail(404,'Not found')
        return FileResponse(Path(__file__).resolve().parents[2]/'assets'/name, media_type='font/ttf',
                            headers={'Cache-Control':'public, max-age=604800'})

    @app.get('/api/sos/config')
    def config():
        return {'enabled':intake_enabled(),'emergency_number':'999','map':sos_tiles(sandbox),
                'server_time':now(),'operator_response_seconds':operator_wait(),'ambulance_flow':2,
                'road_routing':bool(routing_base(sandbox)),
                'address_search':bool(provider_base('GEOCODER',sandbox)),
                'mode':'sandbox' if sandbox else 'live' if enabled() else 'disabled'}

    address_calls=OrderedDict()
    address_lock=Lock()

    @app.post('/api/sos/pickup/search')
    def pickup_search(body:PickupSearch,user=Depends(auth)):
        live()
        base=provider_base('GEOCODER',sandbox)
        if not base: fail(503,'Pickup address search is unconfigured. Place the pickup pin on the map.')
        t=now()
        with address_lock:
            recent=[v for v in address_calls.get(user['id'],[]) if v>t-60]
            if len(recent)>=6: fail(429,'Wait before searching again')
            address_calls[user['id']]=recent+[t]
            address_calls.move_to_end(user['id'])
            if len(address_calls)>1024: address_calls.popitem(last=False)
        try:
            return search_pickup(base,body.address.strip())
        except Exception:
            fail(502,'Address search is temporarily unavailable. Place the pickup pin on the map.')

    @app.get('/api/sos/destinations')
    def destinations(q: str = Query(default='',max_length=220), user=Depends(auth)):
        query = q.strip().casefold()
        with store.db() as db:
            organizations = [org_info(store, row) for row in db.execute(
                'SELECT * FROM sos_orgs WHERE verified=1')]
        matches = (p for p in organizations if query in
                   f"{p['name']} {p['address'] or ''}".casefold())
        return [{k:p[k] for k in ('id','name','address','lat','lng')}
                for p in sorted(matches,key=lambda p:p['name'].casefold())[:20]]

    @app.post('/api/sos/nearby')
    def availability(body:ServiceSearch, user=Depends(auth)):
        live()
        with store.db() as db:
            return nearby(db,store,body.model_dump(),body.equipment,body.category)

    @app.get('/api/sos/requests')
    def patient_requests(user=Depends(auth)):
        with store.db() as db:
            db.execute('BEGIN IMMEDIATE')
            expire(db, store, intake_enabled())
            rs=db.execute('SELECT * FROM sos_requests WHERE patient_id=? ORDER BY created DESC, rowid DESC LIMIT 8',(user['id'],))
            return [detail(db,r,'patient') for r in rs]

    @app.post('/api/sos/requests')
    def submit(body:Intake,user=Depends(auth)):
        live()
        if user['role']!='patient':
            fail(403,'Patient account required')
        payload=body.model_dump(exclude={'request_key'})
        payload['phone']=re.sub(r'\s+','',body.phone)
        if sandbox and payload['phone'] != '01700000000':
            fail(422,'Use 01700000000 for the sandbox pickup contact.')
        if not PHONE.fullmatch(payload['phone']):
            fail(422,'Enter a valid Bangladesh mobile number.')
        with store.db() as db:
            db.execute('BEGIN IMMEDIATE')
            expire(db, store, intake_enabled())
            prior=db.execute('SELECT * FROM sos_requests WHERE patient_id=? AND request_key=?',(user['id'],body.request_key)).fetchone()
            if prior:
                original={k:v for k,v in store.decrypt(prior['payload']).items() if k!='last_driver_reason'}
                original.setdefault('allow_reroute',False)
                original.setdefault('destination',None)
                original.setdefault('emergency',None)
                if original['destination']:
                    original['destination'].setdefault('hospital_id',None)
                    original['destination'].setdefault('address','')
                if original!=payload: fail(409,'Request key was already used for different details.')
                return detail(db,prior,'patient')
            active=db.execute(f'SELECT * FROM sos_requests WHERE patient_id=? AND status IN {ACTIVE}',(user['id'],)).fetchone()
            if active: return detail(db,active,'patient')
            if db.execute('SELECT COUNT(*) FROM sos_requests WHERE patient_id=? AND created>=?',(user['id'],now()-60)).fetchone()[0]>=4:
                fail(429,'Too many requests. If you need urgent help, use 999.')
            org, reason=coverage(db, store, payload, capacity=payload['allow_reroute'])
            key=uid()
            state='queued' if org else 'no_coverage'
            created=now()
            db.execute('INSERT INTO sos_requests VALUES(?,?,?,?,?,?,?,?,?)',
                       (key,user['id'],body.request_key,org,state,created,created,created+operator_wait(),store.encrypt(payload)))
            set_routing_reason(db,key,reason)
            event(db,user['id'],key,state)
            return detail(db,db.execute('SELECT * FROM sos_requests WHERE id=?',(key,)).fetchone(),'patient')

    @app.get('/api/sos/requests/{key}/route')
    def pickup_route(key: str, user=Depends(auth)):
        with store.db() as db:
            row=db.execute('SELECT * FROM sos_requests WHERE id=? AND patient_id=?',
                           (key,user['id'])).fetchone()
            if not row: fail(404,'Request not found')
            if row['status'] not in ('dispatched','en_route'):
                return {'points':[]}
            trip=detail(db,row,'patient')
        location=trip.get('assignment',{}).get('location')
        base=routing_base(sandbox)
        return road_to_pickup(base,location,trip['pickup']) if base and location else {'points':[]}

    @app.post('/api/sos/requests/{key}/cancel')
    def cancel(key:str,user=Depends(auth)):
        with store.db() as db:
            db.execute('BEGIN IMMEDIATE')
            expire(db, store, intake_enabled())
            r=db.execute('SELECT * FROM sos_requests WHERE id=? AND patient_id=?',(key,user['id'])).fetchone()
            if not r: fail(404,'Request not found')
            status=r['status']
            if status in ('queued','awaiting_driver'):
                release(db,key,'cancelled')
                status='cancelled'
            elif status in ('dispatched','en_route','arrived','onboard'):
                status='cancel_requested'
            if status!=r['status']:
                db.execute('UPDATE sos_requests SET status=?,updated=? WHERE id=?',(status,now(),key))
                event(db,user['id'],key,status)
            return detail(db,db.execute('SELECT * FROM sos_requests WHERE id=?',(key,)).fetchone(),'patient')

    @app.get('/api/sos/roles')
    def roles(user=Depends(auth)):
        with store.db() as db:
            rows=db.execute("""SELECT m.org_id,m.role,o.payload FROM sos_members m JOIN sos_orgs o ON o.id=m.org_id
              WHERE m.user_id=? AND m.verified=1 AND o.verified=1""",(user['id'],))
            return [{'org_id':r['org_id'],'role':r['role'],
                     'org_name':store.decrypt(r['payload']).get('name')} for r in rows]

    @app.post('/api/sos/operator/{org}/board')
    def board(org:str,user=Depends(auth)):
        with store.db() as db:
            db.execute('BEGIN IMMEDIATE')
            member(db,user['id'],org,'operator')
            expire(db, store, intake_enabled())
            if intake_enabled():
                db.execute("""UPDATE sos_members SET last_seen=? WHERE user_id=? AND org_id=? AND role='operator'
                    AND last_seen<?""",(now(),user['id'],org,now()-10))
            rows=db.execute(f'SELECT * FROM sos_requests WHERE org_id=? AND (status IN {ACTIVE} OR updated>?) ORDER BY status IN {ACTIVE} DESC,created DESC LIMIT 60',(org,now()-7*86400)).fetchall()
            # The patient app reports when a waiting request first reached an operator's board.
            for r in rows:
                if r['status']=='queued' and not db.execute("""SELECT 1 FROM sos_events e JOIN sos_members m
                        ON m.user_id=e.actor AND m.org_id=? AND m.role='operator'
                        WHERE e.target=? AND e.action='operator_seen'""",(org,r['id'])).fetchone():
                    event(db,user['id'],r['id'],'operator_seen')
            result=[]
            for r in rows:
                result.append(detail(db,r,'operator'))
                if r['status']=='queued':
                    need=result[-1]['patient']
                    fleet=fleet_rows(db,store,org,need)
                    items=ranked(fleet,need['equipment'],need.get('category'))
                    higher=upgrade_pool(fleet,need['equipment'],need.get('category'))
                    if need.get('allow_reroute'):
                        backlog=[store.decrypt(x['payload']) for x in rows if x['id']!=r['id'] and x['status']=='queued']
                        items=spare_vehicles(fleet,backlog,items) or items
                        higher=spare_vehicles(fleet,backlog,higher)
                    result[-1]['recommended']=items[:8]
                    result[-1]['upgrades']=higher[:8]
                else:
                    result[-1]['recommended']=[]
                    result[-1]['upgrades']=[]
            event(db,user['id'],org,'board.view') if rows and not db.execute(
                "SELECT 1 FROM sos_events WHERE target=? AND actor=? AND action='board.view' AND created>?",
                (org,user['id'],now()-60)).fetchone() else None
            from .sos_autopilot import board_info
            autopilot,per=board_info(db,store,org,rows)
            for item in result:
                item['autopilot']=per.get(item['id'])
            payload={'requests':result,'fleet':fleet_rows(db,store,org),'enabled':intake_enabled(),'server_time':now(),
                     'autopilot':autopilot}
        # A routing call never holds SQLite's write lock.
        base=routing_base(sandbox)
        for item in result:
            for name in ('recommended','upgrades'):
                item[name]=road_rank(base,item['patient'],item[name])[:5] if item[name] else []
        return payload

    road_cache=OrderedDict()
    road_lock=Lock()

    def road_metrics(base, pickup, vehicles):
        """Road distance per located vehicle, cached until the vehicle sends a new fix."""
        spot=(round(pickup['lat'],5),round(pickup['lng'],5))
        located=[v for v in vehicles if v.get('location') and (v['location'].get('accuracy') or 0)<=150][:8]
        found,missing={},[]
        with road_lock:
            for v in located:
                key=(spot,v['id'],v['location_recorded'])
                if key in road_cache: found[v['id'],v['location_recorded']]=road_cache[key]
                else: missing.append(v)
        if base and missing:
            fresh=pickup_table(base,missing,pickup)
            with road_lock:
                for (vid,recorded),value in fresh.items():
                    road_cache[spot,vid,recorded]=value
                    while len(road_cache)>512: road_cache.popitem(last=False)
            found.update(fresh)
        return found

    def road_rank(base, pickup, vehicles):
        """Order by road distance where known; others keep their straight-line order after them."""
        if not base: return vehicles
        known=road_metrics(base,pickup,vehicles)
        for v in vehicles:
            metres=known.get((v['id'],v['location_recorded']),(None,))[0]
            v['road_km']=round(metres/1000,1) if metres is not None else None
        return sorted(vehicles,key=lambda v:(v['road_km'] is None, v['road_km'] or 0))

    @app.post('/api/sos/operator/{org}/fleet/{vid}')
    def availability_set(org:str,vid:str,body:Availability,user=Depends(auth)):
        live()
        with store.db() as db:
            db.execute('BEGIN IMMEDIATE')
            member(db,user['id'],org,'operator')
            expire(db, store, intake_enabled())
            row=db.execute('SELECT * FROM sos_vehicles WHERE id=? AND org_id=?',(vid,org)).fetchone()
            if not row: fail(404,'Ambulance not found')
            if db.execute('SELECT 1 FROM sos_assignments WHERE vehicle_id=? AND active=1',(vid,)).fetchone():
                fail(409,'Ambulance already assigned')
            member(db,row['driver_id'],org,'driver')
            db.execute('UPDATE sos_vehicles SET status=? WHERE id=?',(body.status,vid))
            event(db,user['id'],vid,'fleet.'+body.status)
            return {'status':body.status}

    @app.post('/api/sos/operator/{org}/requests/{key}/assign')
    def assign(org:str,key:str,body:Assign,user=Depends(auth)):
        live()
        roads={}
        base=routing_base(sandbox)
        if base and body.vehicle_id is None:
            with store.db() as db:
                member(db,user['id'],org,'operator')
                waiting=db.execute("""SELECT payload FROM sos_requests
                    WHERE org_id=? AND id=? AND status='queued' AND deadline>?""",(org,key,now())).fetchone()
                pickup=store.decrypt(waiting['payload']) if waiting else None
                if pickup:
                    fleet=ranked(fleet_rows(db,store,org,pickup),pickup['equipment'],pickup.get('category'))
                else:
                    fleet=[]
            # A provider request never holds SQLite's assignment write lock.
            if len([v for v in fleet if v['location']])>1:
                roads=road_metrics(base,pickup,fleet)
        with store.db() as db:
            db.execute('BEGIN IMMEDIATE')
            member(db,user['id'],org,'operator')
            expire(db, store, intake_enabled())
            r=db.execute('SELECT * FROM sos_requests WHERE id=? AND org_id=?',(key,org)).fetchone()
            if not r: fail(404,'Request not found')
            if r['status']!='queued' or r['deadline']<=now(): fail(409,'Request is no longer waiting for assignment')
            need=store.decrypt(r['payload'])
            fleet=fleet_rows(db,store,org,need)
            fitting=ranked(fleet,need['equipment'],need.get('category'))
            spare=[]
            if need.get('allow_reroute'):
                backlog=[store.decrypt(item['payload']) for item in db.execute(
                    "SELECT payload FROM sos_requests WHERE org_id=? AND id<>? AND status='queued' AND deadline>? ORDER BY created,rowid",
                    (org,key,now()))]
                spare=spare_vehicles(fleet,backlog,fitting)
            choices=spare or fitting
            if body.vehicle_id is None:
                if not choices: fail(409,'No matching ambulance is available')
                known=[v for v in choices if (v['id'],v['location_recorded']) in roads]
                by_road=len(known)>1 and choices[0] in known
                selected=(min(known,key=lambda v:roads[v['id'],v['location_recorded']][0]) if by_road else choices[0])
                vehicle_id=selected['id']
                upgraded=False
            else:
                vehicle_id=body.vehicle_id
                upgraded=not any(v['id']==vehicle_id for v in fitting)
                if upgraded:
                    higher=upgrade_pool(fleet,need['equipment'],need.get('category'))
                    if not body.upgrade or not any(v['id']==vehicle_id for v in higher):
                        fail(409,'Ambulance is unavailable or does not meet the requested equipment or category')
                    if need.get('allow_reroute'):
                        backlog=[store.decrypt(item['payload']) for item in db.execute(
                            "SELECT payload FROM sos_requests WHERE org_id=? AND id<>? AND status='queued' AND deadline>? ORDER BY created,rowid",
                            (org,key,now()))]
                        if not any(v['id']==vehicle_id for v in spare_vehicles(fleet,backlog,higher)):
                            fail(409,'Choose another vehicle; this one is needed for a different waiting request.')
                elif spare and not any(v['id']==vehicle_id for v in spare):
                    fail(409,'Choose another matching vehicle; this one is needed for a different waiting request.')
            reserve_vehicle(db,store,sandbox,org,key,need,vehicle_id,user['id'])
            if upgraded:
                event(db,user['id'],key,'operator_approved_category_upgrade')
            elif body.vehicle_id is None:
                event(db,user['id'],key,'operator_approved_road_distance' if by_road else 'operator_approved_ranked_vehicle')
            return detail(db,db.execute('SELECT * FROM sos_requests WHERE id=?',(key,)).fetchone(),'operator')

    @app.post('/api/sos/operator/{org}/requests/{key}/decline')
    def decline(org:str,key:str,user=Depends(auth)):
        with store.db() as db:
            db.execute('BEGIN IMMEDIATE')
            member(db,user['id'],org,'operator')
            expire(db, store, intake_enabled())
            r=db.execute("SELECT * FROM sos_requests WHERE id=? AND org_id=? AND status='queued'",(key,org)).fetchone()
            if not r: fail(404,'Waiting request not found')
            if reroute(db,store,r,'operator_declined',exclude_partner=True,allow_new_partner=intake_enabled()):
                return {'status':db.execute('SELECT status FROM sos_requests WHERE id=?',(key,)).fetchone()[0]}
            db.execute("UPDATE sos_requests SET status='no_coverage',updated=? WHERE id=?",(now(),key))
            event(db,user['id'],key,'operator_no_coverage')
            return {'status':'no_coverage'}

    @app.post('/api/sos/operator/{org}/requests/{key}/confirm-cancel')
    def confirm_cancel(org:str,key:str,user=Depends(auth)):
        with store.db() as db:
            db.execute('BEGIN IMMEDIATE')
            member(db,user['id'],org,'operator')
            r=db.execute("SELECT * FROM sos_requests WHERE id=? AND org_id=? AND status='cancel_requested'",(key,org)).fetchone()
            if not r: fail(404,'Cancellation request not found')
            release(db,key,'cancelled','offline')
            db.execute("UPDATE sos_requests SET status='cancelled',updated=? WHERE id=?",(now(),key))
            event(db,user['id'],key,'operator_confirmed_cancellation')
            return {'status':'cancelled'}

    @app.post('/api/sos/operator/{org}/requests/{key}/reassign')
    def reassign(org:str,key:str,user=Depends(auth)):
        live()
        with store.db() as db:
            db.execute('BEGIN IMMEDIATE')
            member(db,user['id'],org,'operator')
            expire(db,store,intake_enabled())
            row=db.execute("SELECT * FROM sos_requests WHERE org_id=? AND id=? AND status='awaiting_driver'",(org,key)).fetchone()
            if not row: fail(409,'Only a pending driver offer can be withdrawn')
            release(db,key,'withdrawn','offline')
            if reroute(db,store,row,'operator_withdrew_offer',allow_new_partner=intake_enabled()):
                return {'status':db.execute('SELECT status FROM sos_requests WHERE id=?',(key,)).fetchone()[0]}
            t=now()
            db.execute("UPDATE sos_requests SET status='queued',deadline=?,updated=? WHERE id=?",(t+operator_wait(),t,key))
            event(db,user['id'],key,'operator_withdrew_offer')
            return {'status':'queued'}

    def driver_record(db,org,attempt,user):
        member(db,user,org,'driver')
        row=db.execute("""SELECT a.* FROM sos_assignments a JOIN sos_vehicles v ON v.id=a.vehicle_id
            WHERE a.id=? AND a.driver_id=? AND a.active=1 AND v.org_id=?""",(attempt,user,org)).fetchone()
        if not row: fail(404,'Assignment is no longer available')
        return row

    @app.get('/api/sos/driver/{org}/jobs')
    def jobs(org:str,user=Depends(auth)):
        with store.db() as db:
            db.execute('BEGIN IMMEDIATE')
            member(db,user['id'],org,'driver')
            expire(db, store, intake_enabled())
            rows=db.execute("""SELECT r.* FROM sos_requests r JOIN sos_assignments a ON a.request_id=r.id
                               WHERE r.org_id=? AND a.driver_id=? AND a.active=1""",(org,user['id'])).fetchall()
            result=[]
            for r in rows:
                item=detail(db,r,'driver')
                if item['status']=='awaiting_driver':
                    need=item.pop('patient',None) or {}
                    # Drivers can only access contact, notes and exact location after acceptance.
                    item.pop('destination',None)
                    hint=db.execute('SELECT km FROM sos_offer_hint WHERE id=?',(item['assignment']['id'],)).fetchone()
                    item['offer']={'straight_km':hint['km'] if hint else None,
                                   'category':need.get('category'),'equipment':need.get('equipment',[])}
                result.append(item)
            return result

    @app.post('/api/sos/driver/{org}/jobs/{attempt}')
    def driver_action(org:str,attempt:str,body:Action,user=Depends(auth)):
        with store.db() as db:
            db.execute('BEGIN IMMEDIATE')
            expire(db, store, intake_enabled())
            a=driver_record(db,org,attempt,user['id'])
            r=db.execute('SELECT * FROM sos_requests WHERE id=?',(a['request_id'],)).fetchone()
            current=r['status']
            key=r['id']
            transitions={('awaiting_driver','accept'):('dispatched','assigned'),
                         ('dispatched','en_route'):('en_route','on_the_way'),
                         ('en_route','arrived'):('arrived','at_patient_location'),
                         ('arrived','onboard'):('onboard','transporting')}
            if body.action=='accept' and current in ('dispatched','en_route','arrived','onboard'):
                return detail(db,r,'driver')
            if current=='awaiting_driver' and body.action=='reject':
                if not body.reason.strip(): fail(422,'Provide a rejection reason')
                release(db,key,'rejected','offline')
                # Keep private response details in an encrypted payload, not the audit text.
                data=store.decrypt(r['payload'])
                data['last_driver_reason']=body.reason.strip()
                db.execute("UPDATE sos_requests SET payload=? WHERE id=?",(store.encrypt(data),key))
                changed=db.execute('SELECT * FROM sos_requests WHERE id=?',(key,)).fetchone()
                if not reroute(db,store,changed,'driver_rejected',allow_new_partner=intake_enabled()):
                    db.execute("UPDATE sos_requests SET status='queued',deadline=?,updated=? WHERE id=?",(now()+operator_wait(),now(),key))
            elif current in ('arrived','onboard','cancel_requested') and body.action=='complete':
                release(db,key,'completed','busy')
                db.execute("UPDATE sos_requests SET status='completed',updated=? WHERE id=?",(now(),key))
            elif (current,body.action) in transitions:
                state,fleet=transitions[current,body.action]
                db.execute('UPDATE sos_requests SET status=?,updated=? WHERE id=?',(state,now(),key))
                db.execute('UPDATE sos_assignments SET status=?,updated=? WHERE id=?',(state,now(),attempt))
                db.execute('UPDATE sos_vehicles SET status=? WHERE id=?',(fleet,a['vehicle_id']))
                if body.action=='accept':
                    db.execute("UPDATE sos_outbox SET state='cancelled' WHERE id=? AND state IN ('queued','leased')",(attempt,))
            else:
                fail(409,'Action cannot be applied to the current status')
            event(db,user['id'],key,'driver.'+body.action)
            fresh=db.execute('SELECT * FROM sos_requests WHERE id=?',(key,)).fetchone()
            if fresh['status'] in ('queued','completed','no_coverage'):
                return {'id':key,'status':fresh['status']}
            return detail(db,fresh,'driver')

    def save_fix(db, vehicle, body, minimum_interval):
        received=now()
        previous=db.execute('SELECT recorded,payload FROM sos_gps WHERE vehicle_id=?',(vehicle,)).fetchone()
        if body.observed_at is not None:
            if not received-35 <= body.observed_at <= received+5:
                fail(422,'Location fix is stale or has an invalid time')
            observed=(store.decrypt(previous['payload']).get('observed_at') if previous else None)
            if observed is not None and body.observed_at <= observed:
                fail(409,'Location fix is older than the last accepted update')
        if previous and received-previous['recorded'] < minimum_interval:
            return False
        point=body.model_dump()
        # Live views only show plausible fixes. A vague fix or an impossible jump is
        # dropped (the driver still counts as signalling); the last good fix stays.
        if (point.get('accuracy') or 0) > MAX_LIVE_ACCURACY_M:
            return False
        if previous and received-previous['recorded'] <= 90:
            before=store.decrypt(previous['payload'])
            metres=distance(before,point)*1000-(before.get('accuracy') or 0)-(point.get('accuracy') or 0)
            if metres > 0 and metres/max(1,received-previous['recorded']) > MAX_SPEED_MPS:
                return False
        if point['observed_at'] is None:
            point.pop('observed_at')
        db.execute('INSERT OR REPLACE INTO sos_gps VALUES(?,?,?)',
                   (vehicle,received,store.encrypt(point)))
        return True

    @app.get('/api/sos/driver/{org}/vehicle')
    def my_vehicle(org:str,user=Depends(auth)):
        with store.db() as db:
            member(db,user['id'],org,'driver')
            mine=[v for v in fleet_rows(db,store,org) if v['driver_id']==user['id']]
            if not mine: return None
            v=mine[0]
            return {k:v.get(k) for k in ('id','status','registration','category','equipment','last_signal','auto_offline')}

    @app.post('/api/sos/driver/{org}/duty')
    def duty(org:str,body:Duty,user=Depends(auth)):
        live()
        with store.db() as db:
            db.execute('BEGIN IMMEDIATE')
            member(db,user['id'],org,'driver')
            expire(db, store, intake_enabled())
            v=db.execute('SELECT id,status FROM sos_vehicles WHERE driver_id=? AND org_id=?',(user['id'],org)).fetchone()
            if not v: fail(409,'No ambulance is assigned to you. Ask your operator.')
            if db.execute('SELECT 1 FROM sos_assignments WHERE vehicle_id=? AND active=1',(v['id'],)).fetchone():
                fail(409,'Finish or hand back the current trip first.')
            status=v['status']
            if status=='busy' and after_own_trip(db,v['id']):
                # Busy only because the driver just finished a trip: the driver decides when they are ready again.
                status='offline'
                db.execute("UPDATE sos_vehicles SET status='offline' WHERE id=?",(v['id'],))
                if not body.on: event(db,user['id'],v['id'],'fleet.driver_off_duty')
            if body.on:
                if status=='offline':
                    db.execute("UPDATE sos_vehicles SET status='available' WHERE id=?",(v['id'],))
                    event(db,user['id'],v['id'],'fleet.driver_on_duty')
                    status='available'
                elif status=='available':
                    touch_signal(db,v['id'])
                else:
                    fail(409,'The operator has marked this ambulance '+status.replace('_',' ')+'. Ask your operator.')
            elif status=='available':
                db.execute("UPDATE sos_vehicles SET status='offline' WHERE id=?",(v['id'],))
                event(db,user['id'],v['id'],'fleet.driver_off_duty')
                status='offline'
            return {'status':status}

    @app.post('/api/sos/driver/{org}/availability-location', status_code=204)
    def availability_location(org:str,body:DriverFix,user=Depends(auth)):
        with store.db() as db:
            db.execute('BEGIN IMMEDIATE')
            member(db,user['id'],org,'driver')
            v=db.execute("SELECT id FROM sos_vehicles WHERE driver_id=? AND org_id=? AND status='available'",
                         (user['id'],org)).fetchone()
            if not v: fail(409,'Your ambulance is not marked available. Ask your operator to mark it available.')
            touch_signal(db,v['id'])
            if save_fix(db,v['id'],body,15):
                event(db,user['id'],v['id'],'driver.availability_location')
            return Response(status_code=204)

    @app.post('/api/sos/driver/{org}/jobs/{attempt}/location')
    def location(org:str,attempt:str,body:DriverFix,user=Depends(auth)):
        with store.db() as db:
            db.execute('BEGIN IMMEDIATE')
            a=driver_record(db,org,attempt,user['id'])
            if a['status'] not in ('dispatched','en_route','arrived','onboard'): fail(409,'Accept the assignment before sharing location')
            if body.observed_at is not None:
                accepted=db.execute("""SELECT created FROM sos_events
                    WHERE target=? AND actor=? AND action='driver.accept' ORDER BY id DESC LIMIT 1""",
                    (a['request_id'],user['id'])).fetchone()
                if body.observed_at < (accepted['created'] if accepted else a['created']):
                    fail(422,'Request a fresh GPS fix after accepting the offer')
            touch_signal(db,a['vehicle_id'])
            if save_fix(db,a['vehicle_id'],body,6):
                event(db,user['id'],a['request_id'],'driver.location')
            return Response(status_code=204)

    from .sos_push import register_push
    register_push(app, store, auth, member)
