"""Blood request alerts through Firebase Cloud Messaging (free).

Set MEDAI_FCM_SERVICE_ACCOUNT to the Firebase service-account JSON (the whole
file's text). Without it nothing is sent and donors see requests when they
open the app.

Messages are data-only, so the app itself shows the alert and can take it
away again ("close") when a request is full or closed. They carry only the
blood group, bag count and hospital name, never phone numbers.
"""
import base64
import json
import os
import threading
import time

import httpx
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding

SCOPE = 'https://www.googleapis.com/auth/firebase.messaging'
_token = {'value': None, 'expires': 0}
_lock = threading.Lock()


def _account():
    raw = os.environ.get('MEDAI_FCM_SERVICE_ACCOUNT', '').strip()
    if not raw:
        return None
    try:
        data = json.loads(raw)
        return data if data.get('private_key') and data.get('client_email') and data.get('project_id') else None
    except ValueError:
        return None


def enabled():
    return _account() is not None


def _b64(data):
    return base64.urlsafe_b64encode(data).rstrip(b'=').decode()


def _access_token(account):
    with _lock:
        if _token['value'] and _token['expires'] > time.time() + 60:
            return _token['value']
        issued = int(time.time())
        head = _b64(json.dumps({'alg': 'RS256', 'typ': 'JWT'}).encode())
        claims = _b64(json.dumps({
            'iss': account['client_email'], 'scope': SCOPE,
            'aud': account.get('token_uri', 'https://oauth2.googleapis.com/token'),
            'iat': issued, 'exp': issued + 3600}).encode())
        key = serialization.load_pem_private_key(account['private_key'].encode(), password=None)
        signature = key.sign(f'{head}.{claims}'.encode(), padding.PKCS1v15(), hashes.SHA256())
        response = httpx.post(account.get('token_uri', 'https://oauth2.googleapis.com/token'), timeout=15, data={
            'grant_type': 'urn:ietf:params:oauth:grant-type:jwt-bearer',
            'assertion': f'{head}.{claims}.{_b64(signature)}'})
        response.raise_for_status()
        body = response.json()
        _token.update(value=body['access_token'], expires=issued + int(body.get('expires_in', 3600)))
        return _token['value']


def _deliver(account, tokens, data, on_invalid):
    try:
        bearer = _access_token(account)
    except Exception:
        return
    url = f"https://fcm.googleapis.com/v1/projects/{account['project_id']}/messages:send"
    with httpx.Client(timeout=15, headers={'Authorization': f'Bearer {bearer}'}) as client:
        for token in tokens:
            try:
                r = client.post(url, json={'message': {
                    'token': token, 'data': data,
                    'android': {'priority': 'high', 'ttl': '86400s'},
                    'apns': {'headers': {'apns-priority': '10'}},
                }})
                if r.status_code in (400, 404) and ('UNREGISTERED' in r.text or 'not-registered' in r.text):
                    if on_invalid:
                        on_invalid(token)
            except Exception:
                continue


def send(tokens, action, request_id, group, bags, hospital, on_invalid=None):
    """Fire and forget: a slow push service never delays the user's tap.

    action: new | close | promoted | answered | withdrawn
    """
    account = _account()
    tokens = [t for t in dict.fromkeys(tokens or []) if t]
    if not account or not tokens:
        return
    data = {'kind': 'blood', 'action': action, 'request_id': request_id,
            'group': group, 'bags': str(bags), 'hospital': hospital[:80]}
    threading.Thread(target=_deliver, args=(account, tokens, data, on_invalid), daemon=True).start()
