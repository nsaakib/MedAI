"""Run against an isolated Uvicorn server with fictional accounts and browser GPS."""
import argparse
from pathlib import Path
from tempfile import TemporaryDirectory
from threading import Thread
import time

from cryptography.fernet import Fernet
import httpx
from playwright.sync_api import expect, sync_playwright
import uvicorn

from app.main import create_app


def run(chrome, screenshots):
    base = 'http://127.0.0.1:8001'
    password = 'Fictional test password 812'
    with TemporaryDirectory(prefix='medai-sos-browser-') as root:
        app = create_app(root, Fernet.generate_key(), False, sos_sandbox=True)
        server = uvicorn.Server(uvicorn.Config(app, host='127.0.0.1', port=8001,
                                              log_level='warning', access_log=False))
        thread = Thread(target=server.run, daemon=True)
        thread.start()
        try:
            expires = time.monotonic() + 8
            while not server.started and time.monotonic() < expires and thread.is_alive():
                time.sleep(.05)
            assert server.started, 'Isolated SOS server did not start on port 8001'
            with httpx.Client(base_url=base) as api:
                def register(name):
                    email = f'{name}@example.test'
                    response = api.post('/api/auth/register',
                                        json={'name':name,'email':email,'password':password})
                    response.raise_for_status()
                    return email, {'Authorization':'Bearer '+response.json()['token']}

                operator_email, operator = register('browser-operator')
                _, patient = register('browser-patient')
                response = api.post('/api/sos/partner/enrollment', headers=operator, json={
                    'name':'Test Operator','organization':'Test Hospital','address':'Fictional Dhaka',
                    'phone':'01700000000','lat':23.81,'lng':90.41,
                })
                response.raise_for_status()
                partner = response.json()
                with sync_playwright() as playwright:
                    browser = playwright.chromium.launch(executable_path=chrome)
                    staff = browser.new_page(viewport={'width':1360,'height':940})
                    driver = browser.new_page(viewport={'width':390,'height':844},
                        geolocation={'latitude':23.808,'longitude':90.415,'accuracy':15},
                        permissions=['geolocation'],is_mobile=True,has_touch=True)
                    page_errors=[]
                    for page in (staff,driver):
                        page.on('pageerror',lambda error: page_errors.append(str(error)))

                    def login(page,email,secret):
                        page.goto(base+'/sos/portal')
                        page.locator('#login input[name=email]').fill(email)
                        page.locator('#login input[name=password]').fill(secret)
                        page.locator('#login button[type=submit], #login button').first.click()
                        expect(page.locator('#workspace')).to_be_visible()

                    login(staff,operator_email,password)
                    expect(staff.get_by_text('Dispatch overview')).to_be_visible()
                    response=api.post('/api/sos/requests',headers=patient,json={
                        'lat':23.81,'lng':90.41,'phone':'01700000000','consent':True,
                        'allow_reroute':True,'request_key':'browser_sos_00001',
                        'category':'basic','equipment':['oxygen'],
                        'address':'Fictional pickup',
                        'destination':{'name':'Test Hospital','pin':{'lat':23.812,'lng':90.405}},
                    })
                    response.raise_for_status()
                    assert response.json()['status']=='queued'
                    staff.get_by_role('button',name='Refresh',exact=True).click()
                    approve=staff.get_by_role('button',name='Approve and notify best driver')
                    expect(approve).to_be_visible()
                    expect(staff.locator('.street-map .map-marker').first).to_be_visible()
                    if screenshots:
                        staff.screenshot(path=str(screenshots/'dispatch-dashboard.png'))
                    approve.click()
                    driver.bring_to_front()
                    login(driver,partner['driver_email'],partner['driver_password'])
                    driver.get_by_role('button',name='Accept assignment').click()
                    expect(driver.get_by_text('Destination hospital: Test Hospital',exact=True)).to_be_visible()
                    # Chrome timestamps its emulated fix when the override is set.
                    driver.context.set_geolocation({'latitude':23.808,'longitude':90.415,'accuracy':15})
                    driver.get_by_role('button',name='Share vehicle location').click()
                    try:
                        expect(driver.get_by_text('Location shared at',exact=False)).to_be_visible(timeout=15000)
                    except AssertionError as error:
                        raise AssertionError(
                            f"Driver GPS status: {driver.locator('#gps-status').inner_text()}. "
                            f"Browser errors: {page_errors}"
                        ) from error
                    trip=api.get('/api/sos/requests',headers=patient).json()[0]
                    assert trip['status']=='dispatched'
                    assert trip['assignment']['location']['lat']==23.808
                    if screenshots:
                        driver.screenshot(path=str(screenshots/'driver-mobile.png'))
                    for action in ('On the way','At patient location','Patient on board','Complete trip'):
                        driver.get_by_role('button',name=action,exact=True).click()
                    expect(driver.get_by_text('No active assignments.')).to_be_visible()
                    assert api.get('/api/sos/requests',headers=patient).json()[0]['status']=='completed'
                    assert not page_errors, page_errors
                    browser.close()
        finally:
            server.should_exit=True
            thread.join(timeout=10)
    print('Browser SOS passed from patient submission through operator approval, browser GPS and completion.')


if __name__ == '__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--chrome')
    parser.add_argument('--screenshots',type=Path)
    args=parser.parse_args()
    if args.screenshots:
        args.screenshots.mkdir(parents=True,exist_ok=True)
    run(args.chrome,args.screenshots)
