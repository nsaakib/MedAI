"""The ৳0 ambulance pilot: this PC behind Tailscale Funnel (owner's decision 2026-12-06).

Reads ONLY backend/.env.pilot, never the development .env, so development keys
(for example an AI provider key) are not exposed to the internet by accident.
Create the file with: python tools/pilot_setup.py
"""
import os
from pathlib import Path

from .sos_dispatch import secure_origin

SETTINGS = Path(__file__).resolve().parents[1] / '.env.pilot'


def load_pilot_settings():
    if not SETTINGS.is_file():
        raise SystemExit('backend/.env.pilot is missing. Run: python tools/pilot_setup.py')
    for line in SETTINGS.read_text(encoding='utf-8').splitlines():
        if '=' in line and not line.lstrip().startswith('#'):
            k, v = line.split('=', 1)
            os.environ[k.strip()] = v.strip().strip('"')
    if os.environ.get('MEDAI_SOS_ENABLED') != '1' or not secure_origin():
        raise SystemExit('The pilot needs MEDAI_SOS_ENABLED=1 and an https MEDAI_SOS_PUBLIC_BASE_URL in .env.pilot.')


# The pilot is the ambulance service only (owner, 2026-12-06). Everything else stays off the
# internet: uploads (disk), OCR models and price lookups (CPU), report AI, documents admin.
OPEN_PREFIXES = ('/api/sos/', '/sos/', '/api/auth/')
OPEN_EXACT = {'/health', '/api/state', '/api/sync'}
READ_ONLY = {'/api/documents'}  # the app lists documents while syncing; no uploads


def allowed(method, path):
    if path.startswith(OPEN_PREFIXES) or path in OPEN_EXACT:
        return True
    return path in READ_ONLY and method in ('GET', 'HEAD')


def create():
    load_pilot_settings()
    from fastapi.responses import JSONResponse
    from .main import create_app
    app = create_app()

    @app.middleware('http')
    async def ambulance_only(request, next_):
        if not allowed(request.method, request.url.path):
            return JSONResponse({'detail': 'This server runs the Med.ai ambulance pilot only.'}, status_code=404,
                                headers={'Cache-Control': 'no-store'})
        return await next_(request)
    return app
