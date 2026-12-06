"""Creates backend/.env.pilot once, with NEW keys and this PC's Tailscale address.

    python tools/pilot_setup.py

It never overwrites an existing file. Afterwards, copy the two keys it prints to a
safe place OFF this PC (paper or a password manager). Without MEDAI_ENCRYPTION_KEY the
pilot database cannot be read; without MEDAI_BACKUP_KEY no backup can be opened.
"""
import json
import shutil
import subprocess
import sys
from pathlib import Path

from cryptography.fernet import Fernet

ROOT = Path(__file__).resolve().parents[1]
SETTINGS = ROOT / '.env.pilot'
TAILSCALE = [shutil.which('tailscale') or r'C:\Program Files\Tailscale\tailscale.exe']


def public_address():
    try:
        status = json.loads(subprocess.run(TAILSCALE + ['status', '--json'], capture_output=True,
                                           text=True, timeout=15, check=True).stdout)
        name = status['Self']['DNSName'].rstrip('.')
    except Exception:
        sys.exit('Could not read the Tailscale address. Is Tailscale running and signed in?')
    return 'https://' + name


def main():
    if SETTINGS.exists():
        sys.exit(f'{SETTINGS} already exists; not overwriting it (the keys inside protect the pilot data).')
    data_key, backup_key = Fernet.generate_key().decode(), Fernet.generate_key().decode()
    base = public_address()
    SETTINGS.write_text('\n'.join([
        '# Med.ai ambulance pilot. Private: never commit or share this file.',
        f'MEDAI_ENCRYPTION_KEY={data_key}',
        f'MEDAI_BACKUP_KEY={backup_key}',
        'MEDAI_DATA_DIR=./pilot-data',
        'MEDAI_OCR_ENABLED=false',
        'MEDAI_SOS_ENABLED=1',
        f'MEDAI_SOS_PUBLIC_BASE_URL={base}',
        '# Local OSRM in WSL (backend/tools/START_LOCAL_ROUTING.ps1). Road distance in km only.',
        'MEDAI_SOS_ROUTING_URL=http://127.0.0.1:5000',
        '# OpenStreetMap tiles: allowed for this small pilot only, within their usage policy.',
        'MEDAI_TILE_URL=https://tile.openstreetmap.org/{z}/{x}/{y}.png',
        'MEDAI_TILE_ATTRIBUTION=© OpenStreetMap contributors',
        '',
    ]), encoding='utf-8')
    print(f'Created {SETTINGS}')
    print(f'Public address: {base}')
    print('\nWrite these two keys down and keep them OFF this PC:')
    print(f'  MEDAI_ENCRYPTION_KEY={data_key}')
    print(f'  MEDAI_BACKUP_KEY={backup_key}')


if __name__ == '__main__':
    main()
