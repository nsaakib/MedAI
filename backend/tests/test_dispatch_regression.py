from concurrent.futures import ThreadPoolExecutor
import time
from cryptography.fernet import Fernet
from fastapi.testclient import TestClient
from app.main import create_app
from app.sos_dispatch import now


def account(client, name):
    password='a good sandbox password'
    session=client.post('/api/auth/register',json=dict(name=name,email=f'{name}@example.test',password=password))
    assert session.status_code==201,session.json()
    return {'Authorization':'Bearer '+session.json()['token']}


def partner(client, name, loc=(23.78,90.40)):
    headers=account(client,name)
    res=client.post('/api/sos/partner/enrollment',headers=headers,
        json=dict(name=name,organization=name,address='Fictional hospital',phone='01700000000',lat=loc[0],lng=loc[1]))
    assert res.status_code==201,res.json()
    info=res.json()
    org=info['organization_id']
    d=client.post('/api/auth/login',json=dict(email=info['driver_email'],password=info['driver_password']))
    assert d.status_code==200
    driver={'Authorization':'Bearer '+d.json()['token']}
    op=f'/api/sos/operator/{org}'
    jobs=f'/api/sos/driver/{org}/jobs'
    board=client.post(op+'/board',headers=headers).json()
    return headers, driver, op, jobs, board['fleet'][0]['id'],org


def body(key,category='basic',equipment=('oxygen',),consent=True):
    return dict(lat=23.78,lng=90.40,consent=True,allow_reroute=consent,phone='01700000000',
                request_key=key,category=category,equipment=list(equipment),address='Fictional pickup')


def client_for(tmp_path):
    app=create_app(tmp_path,Fernet.generate_key(),False,sos_sandbox=True)
    return app,TestClient(app,base_url='http://127.0.0.1:8001')


def configure(c,p,category):
    return c.post(f'/api/sos/partner/{p[5]}/test-fleet',headers=p[0],
                  json={'vehicle_id':p[4],'category':category})


def request(c,pat,key,**kw):
    r=c.post('/api/sos/requests',headers=pat,json=body(key,**kw))
    assert r.status_code==200,r.json()
    return r.json()


def reserve(c,p,item):
    return c.post(p[2]+'/requests/'+item['id']+'/assign',headers=p[0],json={'vehicle_id':p[4]})


def test_hospital_approval_and_pickup_route(tmp_path, monkeypatch):
    from app import sos_route

    monkeypatch.setenv('MEDAI_SOS_SANDBOX_ROUTING_URL', 'https://routing.example.test')
    app,c=client_for(tmp_path)
    p=partner(c,'hospital')
    patient, outsider=account(c,'patient'), account(c,'outsider')
    hospitals=c.get('/api/sos/destinations',params={'q':'hospital'},headers=patient).json()
    assert len(hospitals)==1 and 'phone' not in hospitals[0]
    hospital=hospitals[0]
    destination={'name':hospital['name'],'pin':{'lat':hospital['lat'],'lng':hospital['lng']}}
    data=body('hospital_trip_001') | {'destination':destination,'allow_reroute':True}
    response=c.post('/api/sos/requests',headers=patient,json=data)
    assert response.status_code==200
    trip=response.json()
    assert trip['status']=='queued' and trip['deadline']-trip['created']==90
    assert trip['destination']['name']==destination['name']
    assert c.post('/api/sos/requests',headers=patient,json=data).json()['id']==trip['id']

    approval=p[2]+'/requests/'+trip['id']+'/assign'
    assert c.post(approval,headers=outsider,json={}).status_code==404
    approved=c.post(approval,headers=p[0],json={}).json()
    assert approved['status']=='awaiting_driver'
    assert approved['assignment']['ambulance_id']==p[4]
    assert c.post(approval,headers=p[0],json={}).status_code==409
    offer=c.get(p[3],headers=p[1]).json()[0]
    assert 'destination' not in offer and 'patient' not in offer
    job=p[3]+'/'+approved['assignment']['id']
    path='/api/sos/requests/'+trip['id']+'/route'
    assert c.get(path,headers=patient).json()=={'points':[]}
    assert c.get(path,headers=outsider).status_code==404
    accepted=c.post(job,headers=p[1],json={'action':'accept'}).json()
    assert accepted['destination']['name']==destination['name']
    assert c.post(job,headers=p[1],json={'action':'accept'}).json()['status']=='dispatched'
    assert c.get(path,headers=patient).json()=={'points':[]}
    fix={'lat':23.79,'lng':90.41,'observed_at':now()}
    assert c.post(job+'/location',headers=p[1],json=fix|{'observed_at':now()-60}).status_code==422
    assert c.post(job+'/location',headers=p[1],json=fix).status_code==204
    assert c.post(job+'/location',headers=p[1],json=fix).status_code==409

    class RouterResponse:
        def raise_for_status(self):
            pass

        def json(self):
            return {'routes':[{'distance':1840.4,'duration':301.6,'geometry':{'coordinates':[[90.41,23.79],[90.405,23.784],[90.4,23.78]]}}]}

    def route(url, **kwargs):
        assert url=='https://routing.example.test/route/v1/driving/90.410000,23.790000;90.400000,23.780000'
        assert kwargs['params']['geometries']=='geojson'
        return RouterResponse()

    monkeypatch.setattr(sos_route.httpx,'get',route)
    found=c.get(path,headers=patient).json()
    assert found['points'][1]=={'lat':23.784,'lng':90.405}
    assert (found['distance_m'],found['duration_s'])==(1840,302)
    with app.state.store.db() as db:
        db.execute('UPDATE sos_gps SET recorded=? WHERE vehicle_id=?',(now()-36,p[4]))
    assert c.get(path,headers=patient).json()=={'points':[]}
    for action in ('en_route','arrived','onboard'):
        assert c.post(job,headers=p[1],json={'action':action}).json()['status']==action
    assert request(c,patient,'new_onboard_trip01')['id']==trip['id']
    assert c.post(job,headers=p[1],json={'action':'complete'}).json()['status']=='completed'


def test_emergency_type_and_operator_seen(tmp_path):
    _,c=client_for(tmp_path)
    p=partner(c,'seen_center')
    patient=account(c,'seen_patient')
    bad=c.post('/api/sos/requests',headers=patient,json=body('seen_trip_bad_001')|{'emergency':'unknown'})
    assert bad.status_code==422
    data=body('seen_trip_000001')|{'emergency':'breathing'}
    trip=c.post('/api/sos/requests',headers=patient,json=data).json()
    assert trip['status']=='queued' and trip['seen_at'] is None
    assert c.post('/api/sos/requests',headers=patient,json=data).json()['id']==trip['id']
    board=c.post(p[2]+'/board',headers=p[0]).json()
    assert board['requests'][0]['patient']['emergency']=='breathing'
    seen=c.get('/api/sos/requests',headers=patient).json()[0]['seen_at']
    assert isinstance(seen,int)
    c.post(p[2]+'/board',headers=p[0])
    assert c.get('/api/sos/requests',headers=patient).json()[0]['seen_at']==seen
    with c.app.state.store.db() as db:
        assert db.execute("SELECT COUNT(*) FROM sos_events WHERE target=? AND action='operator_seen'",(trip['id'],)).fetchone()[0]==1


def test_background_worker_reconciles_after_restart_without_viewer(tmp_path, monkeypatch):
    monkeypatch.setenv('MEDAI_SOS_OPERATOR_TIMEOUT','45')
    key=Fernet.generate_key()
    old=create_app(tmp_path,key,False,sos_sandbox=True)
    c=TestClient(old,base_url='http://127.0.0.1:8001')
    partner(c,'stored_partner')
    patient=account(c,'stored_patient')
    trip=request(c,patient,'worker_restart_001',consent=False)
    assert trip['deadline']-trip['created']==45
    with old.state.store.db() as db:
        db.execute('UPDATE sos_requests SET deadline=? WHERE id=?',(now()-1,trip['id']))
    restarted=create_app(tmp_path,key,False,sos_sandbox=True)
    with TestClient(restarted,base_url='http://127.0.0.1:8001'):
        stop=time.monotonic()+5
        while time.monotonic()<stop:
            with restarted.state.store.db() as db:
                state=db.execute('SELECT status FROM sos_requests WHERE id=?',(trip['id'],)).fetchone()[0]
            if state=='no_coverage': break
            time.sleep(.05)
        assert state=='no_coverage'


def test_authenticated_pickup_search_and_provider_failure(tmp_path, monkeypatch):
    from app import sos_route

    _, c=client_for(tmp_path)
    patient=account(c,'address_patient')
    path='/api/sos/pickup/search'
    body={'address':'Fictional Dhaka landmark'}
    assert c.post(path,json=body).status_code==401
    monkeypatch.delenv('MEDAI_SOS_SANDBOX_GEOCODER_URL',raising=False)
    assert c.post(path,headers=patient,json=body).status_code==503
    monkeypatch.setenv('MEDAI_SOS_SANDBOX_GEOCODER_URL','https://search.example.test')

    class Result:
        def raise_for_status(self):
            pass

        def json(self):
            return [{'display_name':'Fictional result','lat':'23.81','lon':'90.41'}]

    def search(url, **kwargs):
        assert url=='https://search.example.test/search'
        assert kwargs['params']['countrycodes']=='bd'
        assert kwargs['params']['q']==body['address']
        return Result()

    monkeypatch.setattr(sos_route.httpx,'get',search)
    assert c.post(path,headers=patient,json=body).json()==[
        {'address':'Fictional result','lat':23.81,'lng':90.41}]

    def outage(*args, **kwargs):
        raise sos_route.httpx.ConnectError('fixture unavailable')

    monkeypatch.setattr(sos_route.httpx,'get',outage)
    assert c.post(path,headers=patient,json=body).status_code==502


def test_screenshot_and_full_advanced_trip(tmp_path):
    app,c=client_for(tmp_path)
    p=partner(c,'organization')
    pat=account(c,'patient')
    other=account(c,'outsider')
    req=body('screen_reproduction_01',equipment=('oxygen','stretcher','ventilator'))
    f={k:req[k] for k in ('lat','lng','equipment','category')}
    results=c.post('/api/sos/nearby',headers=pat,json=f).json()
    assert results[0]['compatible_fleet']==results[0]['dispatch_slots']==0
    first=request(c,pat,'screen_reproduction_01',equipment=('oxygen','stretcher','ventilator'))
    assert first['status']=='no_coverage' and first['reason']=='equipment_or_category_unavailable'
    assert c.post(p[2]+'/board',headers=p[0]).json()['requests']==[]
    assert c.post(f'/api/sos/partner/{p[5]}/test-fleet',headers=other,
                  json={'vehicle_id':p[4],'category':'advanced'}).status_code==404
    assert configure(c,p,'advanced').status_code==200
    # A Basic request may only get the Advanced vehicle as an upgrade the operator confirms.
    upgrade=request(c,pat,'screen_reproduction_02',equipment=('ventilator',))
    assert upgrade['status']=='queued'
    row=next(x for x in c.post(p[2]+'/board',headers=p[0]).json()['requests'] if x['id']==upgrade['id'])
    assert row['recommended']==[] and [v['id'] for v in row['upgrades']]==[p[4]]
    assign=p[2]+'/requests/'+upgrade['id']+'/assign'
    assert c.post(assign,headers=p[0],json={}).status_code==409
    assert c.post(assign,headers=p[0],json={'vehicle_id':p[4]}).status_code==409
    assert c.post('/api/sos/requests/'+upgrade['id']+'/cancel',headers=pat).json()['status']=='cancelled'
    new=request(c,pat,'screen_reproduction_03',category='advanced',equipment=('oxygen','stretcher','ventilator'))
    assert new['status']=='queued' and new['org']['id']==p[5]
    assert configure(c,p,'basic').status_code==409
    held=reserve(c,p,new).json()
    assert held['status']=='awaiting_driver' and held['assignment']['sms']['state']=='manual'
    assert 'patient' not in c.get(p[3],headers=p[1]).json()[0]
    assert c.get('/api/sos/requests',headers=pat).json()[0]['assignment']['driver'] is None
    job=p[3]+'/'+held['assignment']['id']
    for action,status in [('accept','dispatched'),('en_route','en_route'),('arrived','arrived'),('complete','completed')]:
        assert c.post(job,headers=p[1],json={'action':action}).json()['status']==status
        assert c.get('/api/sos/requests',headers=pat).json()[0]['status']==status


def test_balancing_and_no_match_reason(tmp_path):
    app,c=client_for(tmp_path)
    partners=[partner(c,'partner-a'),partner(c,'partner-b',(23.783,90.40))]
    h=[account(c,'patient-a'),account(c,'patient-b'),account(c,'patient-c')]
    with ThreadPoolExecutor(max_workers=2) as pool:
        jobs=list(pool.map(lambda n:request(c,h[n],f'patient_balancing_{n:03}'),range(2)))
    assert sorted(j['org']['id'] for j in jobs)==sorted(p[5] for p in partners)
    assert {j['status'] for j in jobs}=={'queued'}
    third=request(c,h[2],'patient_balancing_002')
    assert third['reason']=='matching_vehicles_busy'


def test_decline_fails_over_without_sharing_with_declined_partner(tmp_path):
    app,c=client_for(tmp_path)
    partners=[partner(c,'partner-a'),partner(c,'partner-b')]
    h=account(c,'patient')
    first=request(c,h,'partner_decline_001')
    old=next(p for p in partners if p[5]==first['org']['id'])
    replacement=next(p for p in partners if p is not old)
    path=old[2]+'/requests/'+first['id']+'/decline'
    assert c.post(path,headers=old[0],json={}).json()['status']=='queued'
    routed=c.get('/api/sos/requests',headers=h).json()[0]
    assert routed['id']==first['id'] and routed['rerouted']
    assert routed['org']['id']==replacement[5] and 'assignment' not in routed
    assert c.post(old[2]+'/board',headers=old[0]).json()['requests']==[]
    assert reserve(c,old,first).status_code==404
    assert reserve(c,replacement,first).status_code==200


def test_driver_timeout_and_stale_accept(tmp_path):
    app,c=client_for(tmp_path)
    partners=[partner(c,'partner-a'),partner(c,'partner-b')]
    h=account(c,'patient')
    first=request(c,h,'test_driver_timeout_0001')
    old=next(p for p in partners if p[5]==first['org']['id'])
    replacement=next(p for p in partners if p is not old)
    held=reserve(c,old,first).json()
    with app.state.store.db() as db:
        db.execute('UPDATE sos_requests SET deadline=? WHERE id=?',(now()-1,first['id']))
    fresh=c.get('/api/sos/requests',headers=h).json()[0]
    assert fresh['org']['id']==replacement[5] and fresh['status']=='queued'
    late=old[3]+'/'+held['assignment']['id']
    assert c.post(late,headers=old[1],json={'action':'accept'}).status_code==404
    new=reserve(c,replacement,fresh).json()
    rid=new['assignment']['id']
    assert c.post(replacement[3]+'/'+rid,headers=replacement[1],json={'action':'accept'}).json()['status']=='dispatched'


def test_reroute_requires_consent_and_stays_sandbox_only(tmp_path):
    app,c=client_for(tmp_path)
    partners=[partner(c,'partner-a'),partner(c,'partner-b')]
    h=account(c,'patient')
    first=request(c,h,'legacy_consent_request_0001',consent=False)
    old=next(p for p in partners if p[5]==first['org']['id'])
    assert c.post(old[2]+'/requests/'+first['id']+'/decline',headers=old[0],json={}).json()['status']=='no_coverage'
    assert c.get('/api/sos/requests',headers=h).json()[0]['org']['id']==old[5]
    assert request(c,h,'legacy_consent_request_0001',consent=False)['id']==first['id']
    app.state.sos_sandbox=False  # endpoint refuses changes even from an operator if not sandbox
    assert configure(c,old,'advanced').status_code==404


def test_queued_general_request_does_not_consume_only_advanced_vehicle():
    from app.sos_dispatch import spare_vehicles, ranked
    advanced={'id':'a','status':'available','equipment':['oxygen','ventilator'],
              'category':'advanced','distance_km':0.1}
    basic={'id':'b','status':'available','equipment':['oxygen'],
           'category':'basic','distance_km':0.3}
    fleet=[advanced,basic]
    general={'equipment':['oxygen'], 'category':None}
    fitting=ranked(fleet,['ventilator'],'advanced')
    assert spare_vehicles(fleet,[general],fitting)==[advanced]
    assert spare_vehicles([advanced],[general],fitting)==[]
    reserved_for_specific={'equipment':['ventilator'],'category':'advanced'}
    assert spare_vehicles(fleet,[general,reserved_for_specific],fitting)==[]


def test_operator_timeout_advances_then_finishes_with_no_coverage(tmp_path):
    app,c=client_for(tmp_path)
    partners=[partner(c,'partner-a'),partner(c,'partner-b')]
    h=account(c,'patient')
    first=request(c,h,'test_operator_timeout_01')
    old=next(p for p in partners if p[5]==first['org']['id'])
    for ix in range(2):
        with app.state.store.db() as db:
            db.execute('UPDATE sos_requests SET deadline=? WHERE id=?',(now()-1,first['id']))
        fresh=c.get('/api/sos/requests',headers=h).json()[0]
        assert fresh['id']==first['id']
        if ix==0:
            assert fresh['status']=='queued' and fresh['org']['id']!=old[5]
        else:
            assert fresh['status']=='no_coverage' and fresh['reason']=='partners_exhausted'
    assert c.post(old[2]+'/board',headers=old[0]).json()['requests']==[]


def test_operator_cannot_take_scarce_vehicle_when_other_matching_vehicle_exists(tmp_path):
    app,c=client_for(tmp_path)
    main=partner(c,'main-team')
    another=partner(c,'second-team')
    assert configure(c,main,'advanced').status_code==200
    with app.state.store.db() as db:
        db.execute("UPDATE sos_members SET org_id=? WHERE org_id=? AND role='driver'",(main[5], another[5]))
        db.execute('UPDATE sos_vehicles SET org_id=? WHERE id=?',(main[5],another[4]))
        db.execute('UPDATE sos_orgs SET verified=0 WHERE id=?',(another[5],))
    general=account(c,'general-patient')
    specific=account(c,'equipment-patient')
    left=request(c,general,'general_waiting_001',category=None)
    right=request(c,specific,'specific_waiting_01',category='advanced',equipment=('ventilator',))
    assert left['status']==right['status']=='queued'
    queue=c.post(main[2]+'/board',headers=main[0]).json()['requests']
    assert next(x for x in queue if x['id']==left['id'])['recommended'][0]['id']==another[4]
    assert reserve(c,main,left).status_code==409
    assert reserve(c,main,right).status_code==200
    assert c.post(main[2]+'/requests/'+left['id']+'/assign',headers=main[0],
                  json={'vehicle_id':another[4]}).status_code==200


def test_tile_url_accepts_only_a_plain_provider_key(monkeypatch):
    from app.map_policy import map_config

    monkeypatch.setenv('MEDAI_TILE_ATTRIBUTION','OpenStreetMap contributors')
    base='https://tiles.example.test/{z}/{x}/{y}.png'
    for url,allowed in ((base,True),(base+'?api_key=abcd-1234-efgh',True),
                        (base+'?api_key=',False),(base+'?api_key=abcd1234&x=1',False),
                        (base+'?token=abcd1234',False),('http'+base[5:],False)):
        monkeypatch.setenv('MEDAI_TILE_URL',url)
        assert (map_config()['tiles']==url)==allowed


def test_sandbox_has_no_simulated_fleet(tmp_path):
    app,c=client_for(tmp_path)
    assert app.state.sos_sandbox
    assert c.get('/api/ambulance-simulation/demo/fleet',headers=account(c,'patient')).status_code==404


def test_routing_url_allows_plain_http_only_on_this_machine(monkeypatch):
    from app.sos_route import routing_base
    for url,expected in (('http://127.0.0.1:5000','http://127.0.0.1:5000'),('http://localhost:5000/','http://localhost:5000'),
                         ('https://routing.example.test','https://routing.example.test'),
                         ('http://routing.example.test',None),('http://127.0.0.1.example.test',None),
                         ('http://user:pw@127.0.0.1:5000',None),('ftp://127.0.0.1',None)):
        monkeypatch.setenv('MEDAI_SOS_SANDBOX_ROUTING_URL',url)
        assert routing_base(True)==expected,url

