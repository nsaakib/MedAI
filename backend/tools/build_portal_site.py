"""Build the ambulance partner portal as a static site for Cloudflare Pages.

    MEDAI_API_URL=https://<your-service>.onrender.com python backend/tools/build_portal_site.py

Cloudflare Pages settings (Git integration):
    Build command:           python backend/tools/build_portal_site.py
    Build output directory:  backend/portal_site
    Environment variable:    MEDAI_API_URL = https://<your-service>.onrender.com

On the Render service set MEDAI_PORTAL_ORIGINS to the Pages address
(for example https://medai-portal.pages.dev) so the browser may call the API.
The site is only HTML/CSS/JS: every request still goes to the backend, which
checks the sign-in exactly as before.
"""
import html
import os
import shutil
import sys
from pathlib import Path
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parents[2]
WEB = ROOT / 'backend' / 'app' / 'sos_web'
OUT = ROOT / 'backend' / 'portal_site'
FONTS = ('Inter.ttf', 'NotoSansBengali.ttf')


def api_url():
    value = os.getenv('MEDAI_API_URL', '').strip().rstrip('/')
    url = urlsplit(value)
    if url.scheme != 'https' or not url.hostname or url.path not in ('', '/') or url.query:
        sys.exit('Set MEDAI_API_URL to the https address of the backend, e.g. https://medai.onrender.com')
    return f'https://{url.netloc}'


def main():
    api = api_url()
    if OUT.exists():
        shutil.rmtree(OUT)
    (OUT / 'sos' / 'fonts').mkdir(parents=True)

    page = (WEB / 'portal.html').read_text(encoding='utf-8')
    meta = f'<meta name="medai-api" content="{html.escape(api, quote=True)}">'
    assert '<head>' in page
    page = page.replace('<head>', '<head>\n' + meta, 1)
    (OUT / 'sos' / 'portal.html').write_text(page, encoding='utf-8')
    for name in ('portal.js', 'portal.css', 'portal-sw.js', 'privacy.html', 'privacy.css'):
        shutil.copy2(WEB / name, OUT / 'sos' / name)
    for name in FONTS:
        shutil.copy2(ROOT / 'assets' / name, OUT / 'sos' / 'fonts' / name)

    (OUT / 'index.html').write_text(
        '<!doctype html><meta charset="utf-8"><meta http-equiv="refresh" content="0; url=/sos/portal">'
        '<title>Med.ai</title><a href="/sos/portal">Med.ai partner portal</a>\n', encoding='utf-8')

    # Same protections the backend sends, with the API host allowed for fetch().
    # Map tiles come from whichever https tile server the backend is configured with.
    (OUT / '_headers').write_text(f"""/sos/portal
  Content-Security-Policy: default-src 'self'; script-src 'self'; style-src 'self'; img-src 'self' blob: https:; connect-src 'self' {api}; frame-ancestors 'none'; base-uri 'none'
  Referrer-Policy: strict-origin-when-cross-origin
  X-Content-Type-Options: nosniff
/sos/privacy
  Content-Security-Policy: default-src 'none'; style-src 'self'; font-src 'self'; frame-ancestors 'none'; base-uri 'none'
/sos/portal-sw.js
  Cache-Control: no-cache
/sos/fonts/*
  Cache-Control: public, max-age=604800
""", encoding='utf-8')
    print(f'Portal site for {api} -> {OUT}')


if __name__ == '__main__':
    main()
