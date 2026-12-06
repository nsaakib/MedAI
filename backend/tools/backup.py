"""Encrypted backups of the Med.ai data folder, with a restore that is tested.

    python tools/backup.py new-key
        Prints a new backup key. Keep it OUTSIDE this PC (paper, password manager).
        Without it no backup can be opened. tools/pilot_setup.py puts one in backend/.env.pilot.

    python tools/backup.py backup  --data DIR --out DIR [--keep 14]
        Copies the live database safely (SQLite backup API, works while the server runs),
        adds the documents folder and writes one encrypted file, medai-YYYYMMDD-HHMMSS.backup.
        Then it opens the new file again and checks it (see verify). Old backups beyond
        --keep are deleted only after the new one is verified.

    python tools/backup.py verify  FILE
        Decrypts into a temporary folder, runs SQLite's integrity check and counts rows.
        Nothing is written outside the temporary folder.

    python tools/backup.py restore FILE --to NEW_DIR
        Restores into a NEW, empty folder. It never overwrites the live data folder:
        stop the server, then point MEDAI_DATA_DIR (or the sandbox folder) at NEW_DIR.

The backup key is separate from MEDAI_ENCRYPTION_KEY. Records inside the database stay
encrypted with that key too, so a restore also needs the original MEDAI_ENCRYPTION_KEY.
Keep both keys safe and apart from the backup files.
"""
import argparse
import io
import os
import sqlite3
import sys
import tarfile
import tempfile
import time
from pathlib import Path

from cryptography.fernet import Fernet, InvalidToken

MAGIC = b'MEDAI-BACKUP-1\n'
PREFIX, SUFFIX = 'medai-', '.backup'


def load_env():
    # The pilot's settings first (they hold its backup key), then the development .env.
    root = Path(__file__).resolve().parents[1]
    for env in (root / '.env.pilot', root / '.env'):
        if env.exists():
            for line in env.read_text(encoding='utf-8').splitlines():
                if '=' in line and not line.lstrip().startswith('#'):
                    k, v = line.split('=', 1)
                    os.environ.setdefault(k.strip(), v.strip().strip('"'))


def cipher():
    load_env()
    key = os.environ.get('MEDAI_BACKUP_KEY', '').strip()
    if not key:
        sys.exit('MEDAI_BACKUP_KEY is not set. Run "python tools/backup.py new-key" first and keep the key off this PC.')
    try:
        return Fernet(key)
    except ValueError:
        sys.exit('MEDAI_BACKUP_KEY is not a valid backup key.')


def snapshot(data: Path, work: Path):
    """A consistent copy of the database plus the documents folder."""
    source = data / 'medai.db'
    if not source.is_file():
        sys.exit(f'No medai.db in {data}.')
    copy = work / 'medai.db'
    live = sqlite3.connect(f'file:{source.as_posix()}?mode=ro', uri=True, timeout=30)
    target = sqlite3.connect(copy)
    try:
        live.backup(target)
    finally:
        target.close()
        live.close()
    raw = io.BytesIO()
    with tarfile.open(fileobj=raw, mode='w:gz') as tar:
        tar.add(copy, arcname='medai.db')
        documents = data / 'documents'
        if documents.is_dir():
            tar.add(documents, arcname='documents')
    return raw.getvalue()


def unpack(file: Path, to: Path):
    blob = file.read_bytes()
    if not blob.startswith(MAGIC):
        sys.exit(f'{file.name} is not a Med.ai backup.')
    try:
        raw = cipher().decrypt(blob[len(MAGIC):])
    except InvalidToken:
        sys.exit('Wrong backup key, or the file is damaged.')
    with tarfile.open(fileobj=io.BytesIO(raw), mode='r:gz') as tar:
        for member in tar.getmembers():
            if not (member.isfile() or member.isdir()) or member.name.startswith(('/', '\\')) or '..' in Path(member.name).parts:
                sys.exit('Unexpected entry in the backup; not restoring it.')
        tar.extractall(to, filter='data')


def check(folder: Path):
    db = sqlite3.connect(folder / 'medai.db')
    try:
        result = db.execute('PRAGMA integrity_check').fetchone()[0]
        if result != 'ok':
            sys.exit(f'Integrity check failed: {result}')
        counts = {}
        for table in ('users', 'sos_orgs', 'sos_vehicles', 'sos_requests'):
            try:
                counts[table] = db.execute(f'SELECT COUNT(*) FROM {table}').fetchone()[0]
            except sqlite3.OperationalError:
                counts[table] = None
        return counts
    finally:
        db.close()


def verify(file: Path):
    with tempfile.TemporaryDirectory() as tmp:
        unpack(file, Path(tmp))
        return check(Path(tmp))


def backup(data: Path, out: Path, keep: int):
    out.mkdir(parents=True, exist_ok=True)
    box = cipher()
    with tempfile.TemporaryDirectory() as tmp:
        raw = snapshot(data, Path(tmp))
    name = out / f'{PREFIX}{time.strftime("%Y%m%d-%H%M%S")}{SUFFIX}'
    partial = name.with_suffix('.partial')
    partial.write_bytes(MAGIC + box.encrypt(raw))
    partial.replace(name)
    counts = verify(name)
    old = sorted(out.glob(f'{PREFIX}*{SUFFIX}'))[:-keep] if keep > 0 else []
    for f in old:
        f.unlink()
    return name, counts, len(old)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest='cmd', required=True)
    sub.add_parser('new-key')
    b = sub.add_parser('backup')
    b.add_argument('--data', required=True, type=Path)
    b.add_argument('--out', required=True, type=Path)
    b.add_argument('--keep', type=int, default=14)
    v = sub.add_parser('verify')
    v.add_argument('file', type=Path)
    r = sub.add_parser('restore')
    r.add_argument('file', type=Path)
    r.add_argument('--to', required=True, type=Path)
    a = p.parse_args()
    if a.cmd == 'new-key':
        print(Fernet.generate_key().decode())
    elif a.cmd == 'backup':
        name, counts, removed = backup(a.data, a.out, a.keep)
        print(f'Backup written and verified: {name}')
        print('Rows:', counts, f'| old backups removed: {removed}')
    elif a.cmd == 'verify':
        print('Backup OK. Rows:', verify(a.file))
    else:
        if a.to.exists() and any(a.to.iterdir()):
            sys.exit(f'{a.to} is not empty. Restore only into a new, empty folder.')
        a.to.mkdir(parents=True, exist_ok=True)
        unpack(a.file, a.to)
        print(f'Restored into {a.to}. Rows:', check(a.to))
        print('Stop the server, then point MEDAI_DATA_DIR at this folder. The original MEDAI_ENCRYPTION_KEY is still needed.')


if __name__ == '__main__':
    main()
