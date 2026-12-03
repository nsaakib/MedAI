"""Local-only, in-memory ambulance dispatch SIMULATOR. Never use for actual emergency dispatch."""
from __future__ import annotations
import math
import os
import threading
import uuid
from datetime import datetime, timezone
from typing import Literal
from fastapi import APIRouter, Depends, HTTPException, Header
from contextvars import ContextVar
from collections import OrderedDict
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field

app = APIRouter()
lock = threading.RLock()

class Point(BaseModel):
    lat: float = Field(ge=-90, le=90)
    lng: float = Field(ge=-180, le=180)

class RequestIn(BaseModel):
    pickup: Point
    destination: Point
    patient_label: str = Field(default="Demo patient", max_length=80)
    vehicle_type: Literal["basic", "icu"] = "basic"

class LocationIn(BaseModel):
    location: Point

class FleetItem(BaseModel):
    id: str
    label: str
    vehicle_type: Literal["basic", "icu"]
    location: Point
    available: bool = True

class RequestOut(BaseModel):
    id: str
    pickup: Point
    destination: Point
    patient_label: str
    vehicle_type: Literal["basic", "icu"]
    status: Literal["offered", "assigned", "en_route", "arrived", "in_trip", "completed", "declined", "cancelled"]
    vehicle_id: str | None = None
    created_at: str
    updated_at: str
    events: list[str]

initial_fleet: dict[str, FleetItem] = {
    'AMB-101': FleetItem(id='AMB-101', label='Demo Basic 101', vehicle_type='basic', location=Point(lat=23.8105, lng=90.4120)),
    'AMB-102': FleetItem(id='AMB-102', label='Demo Basic 102', vehicle_type='basic', location=Point(lat=23.7945, lng=90.4030)),
    'AMB-201': FleetItem(id='AMB-201', label='Demo ICU 201', vehicle_type='icu', location=Point(lat=23.8210, lng=90.4260)),
}
active_state = ContextVar('ambulance_simulation_state')
class ScopedMap:
    def __init__(self, key): self.key = key
    def data(self): return active_state.get()[self.key]
    def __getitem__(self, key): return self.data()[key]
    def __setitem__(self, key, value): self.data()[key] = value
    def __contains__(self, key): return key in self.data()
    def values(self): return self.data().values()
    def clear(self): self.data().clear()
fleet = ScopedMap('fleet')
requests = ScopedMap('requests')

def now() -> str:
    return datetime.now(timezone.utc).isoformat()

def distance_km(a: Point, b: Point) -> float:
    r = 6371.0
    dlat = math.radians(b.lat-a.lat)
    dlon = math.radians(b.lng-a.lng)
    x = math.sin(dlat/2)**2+math.cos(math.radians(a.lat))*math.cos(math.radians(b.lat))*math.sin(dlon/2)**2
    return 2*r*math.asin(min(1, math.sqrt(x)))

def fail_if_not_allowed(x_demo_key: str | None):
    # Optional local test authorization. Never treat this as production authentication.
    key = None  # Existing Med.ai authentication protects every route.
    if key and x_demo_key != key:
        raise HTTPException(401, 'Missing or incorrect local demo key')

def get_request(req_id: str) -> RequestOut:
    if req_id not in requests:
        raise HTTPException(404, 'Request not found')
    return requests[req_id]

def update(req: RequestOut, status: str, event: str) -> RequestOut:
    req.status = status
    req.updated_at = now()
    req.events.append(f'{req.updated_at} {event}')
    return req

@app.get('/demo/health')
def health():
    return {'status': 'ok', 'mode': 'SIMULATION_ONLY', 'emergency_number': '999'}

@app.get('/demo/fleet', response_model=list[FleetItem])
def list_fleet():
    with lock:
        return list(fleet.values())

@app.get('/demo/nearby')
def nearby(lat: float, lng: float, vehicle_type: Literal['basic','icu'] = 'basic'):
    p = Point(lat=lat, lng=lng)
    with lock:
        return sorted([
            {'vehicle': item.model_dump(), 'distance_km': round(distance_km(p,item.location), 2)}
            for item in fleet.values() if item.available and item.vehicle_type == vehicle_type
        ], key=lambda x:x['distance_km'])

@app.post('/demo/requests', response_model=RequestOut, status_code=201)
def create_request(data: RequestIn, x_demo_key: str | None = Header(default=None)):
    fail_if_not_allowed(x_demo_key)
    with lock:
        if len(requests.data()) >= 100:
            raise HTTPException(409, 'Reset this simulation before creating more requests')
        available = [v for v in fleet.values() if v.available and v.vehicle_type == data.vehicle_type]
        if not available:
            raise HTTPException(409, 'No simulated ambulances available of selected type')
        chosen = min(available, key=lambda v:distance_km(data.pickup,v.location))
        chosen.available = False  # Reserve during driver offer to prevent double assignment.
        stamp = now()
        req = RequestOut(id=uuid.uuid4().hex[:12], pickup=data.pickup, destination=data.destination,
                         patient_label=data.patient_label, vehicle_type=data.vehicle_type,
                         status='offered', vehicle_id=chosen.id, created_at=stamp, updated_at=stamp,
                         events=[f'{stamp} Simulation request offered to {chosen.id}'])
        requests[req.id] = req
        return req

@app.get('/demo/requests', response_model=list[RequestOut])
def list_requests():
    with lock:
        return sorted(requests.values(), key=lambda r:r.created_at, reverse=True)

@app.get('/demo/requests/{req_id}', response_model=RequestOut)
def request_status(req_id: str):
    with lock:
        return get_request(req_id)

@app.post('/demo/requests/{req_id}/accept', response_model=RequestOut)
def accept(req_id: str, x_demo_key: str | None = Header(default=None)):
    fail_if_not_allowed(x_demo_key)
    with lock:
        req = get_request(req_id)
        if req.status != 'offered':
            raise HTTPException(409, f'Cannot accept from {req.status}')
        return update(req, 'assigned', 'Simulated driver accepted')

@app.post('/demo/requests/{req_id}/decline', response_model=RequestOut)
def decline(req_id: str, x_demo_key: str | None = Header(default=None)):
    fail_if_not_allowed(x_demo_key)
    with lock:
        req = get_request(req_id)
        if req.status != 'offered':
            raise HTTPException(409, f'Cannot decline from {req.status}')
        fleet[req.vehicle_id].available = True
        return update(req, 'declined', 'Simulated driver declined; no automatic reassignment in MVP')

transitions = {'assigned':'en_route', 'en_route':'arrived', 'arrived':'in_trip', 'in_trip':'completed'}
@app.post('/demo/requests/{req_id}/advance', response_model=RequestOut)
def advance(req_id: str, x_demo_key: str | None = Header(default=None)):
    fail_if_not_allowed(x_demo_key)
    with lock:
        req = get_request(req_id)
        if req.status not in transitions:
            raise HTTPException(409, f'Cannot advance from {req.status}')
        state = transitions[req.status]
        v = fleet[req.vehicle_id]
        if state == 'arrived':
            v.location = req.pickup.model_copy(deep=True)
        if state == 'completed':
            v.location = req.destination.model_copy(deep=True)
            v.available = True
        return update(req, state, f'Simulated status changed to {state}')

@app.post('/demo/requests/{req_id}/location', response_model=FleetItem)
def location(req_id: str, payload: LocationIn, x_demo_key: str | None = Header(default=None)):
    fail_if_not_allowed(x_demo_key)
    with lock:
        req = get_request(req_id)
        if req.status not in ('assigned','en_route','arrived','in_trip'):
            raise HTTPException(409, 'Location cannot update in current state')
        v = fleet[req.vehicle_id]
        v.location = payload.location
        update(req,req.status,'Simulated GPS update')
        return v

@app.post('/demo/requests/{req_id}/cancel', response_model=RequestOut)
def cancel(req_id: str, x_demo_key: str | None = Header(default=None)):
    fail_if_not_allowed(x_demo_key)
    with lock:
        req = get_request(req_id)
        if req.status in ('completed','cancelled','declined'):
            raise HTTPException(409, f'Cannot cancel from {req.status}')
        if req.vehicle_id:
            fleet[req.vehicle_id].available = True
        return update(req, 'cancelled', 'Simulation request cancelled')

@app.post('/demo/reset')
def reset(x_demo_key: str | None = Header(default=None)):
    fail_if_not_allowed(x_demo_key)
    with lock:
        requests.clear()
        for vehicle in fleet.values(): vehicle.available = True
        fleet['AMB-101'].location = Point(lat=23.8105,lng=90.4120)
        fleet['AMB-102'].location = Point(lat=23.7945,lng=90.4030)
        fleet['AMB-201'].location = Point(lat=23.8210,lng=90.4260)
    return {'status':'reset','mode':'SIMULATION_ONLY'}



def register_ambulance_simulation(main_app, auth):
    # Bounded, per-account fictional sessions, independent of patient/SOS records.
    sessions = OrderedDict()
    async def scope(user=Depends(auth)):
        with lock:
            key = user['id']
            if key not in sessions:
                if len(sessions) >= 200:
                    sessions.popitem(last=False)
                sessions[key] = {'fleet': {k:v.model_copy(deep=True) for k,v in initial_fleet.items()}, 'requests': {}}
            sessions.move_to_end(key)
            state = sessions[key]
        token = active_state.set(state)
        try:
            yield
        finally:
            active_state.reset(token)
    main_app.include_router(app, prefix='/api/ambulance-simulation', dependencies=[Depends(scope)])
