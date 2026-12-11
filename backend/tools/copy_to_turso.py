"""Copy an existing local Med.ai database (and its saved report files) into Turso.

    set MEDAI_TURSO_URL=libsql://<database>-<org>.turso.io
    set MEDAI_TURSO_TOKEN=<token>
    python tools/copy_to_turso.py <data folder>        e.g. data  or  pilot-data

Run once, before pointing the Render service at the Turso database. The copy
keeps the encrypted payloads as they are, so Render must use the same
MEDAI_ENCRYPTION_KEY as the source. Refuses to write into a database that
already has accounts, so it cannot overwrite live data.
"""
import sqlite3
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from app import dbcompat  # noqa: E402


def main(folder):
    folder = Path(folder)
    source = sqlite3.connect(folder / 'medai.db')
    if not dbcompat.turso_settings():
        sys.exit('Set MEDAI_TURSO_URL and MEDAI_TURSO_TOKEN first.')
    target = dbcompat.connect(None)
    tables = source.execute("SELECT name,sql FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' "
                            "ORDER BY rowid").fetchall()
    existing = {r[0] for r in target.execute("SELECT name FROM sqlite_master WHERE type='table'").fetchall()}
    if 'users' in existing and target.execute('SELECT COUNT(*) FROM users').fetchone()[0]:
        sys.exit('The Turso database already has accounts. Nothing was copied.')
    target.execute('PRAGMA foreign_keys=OFF')
    # Full-text search tables create their own helper tables (x_data, x_idx...);
    # those are rebuilt by the database itself, so they are not copied.
    virtual = [n for n, sql in tables if (sql or '').upper().startswith('CREATE VIRTUAL TABLE')]
    shadow = {f'{v}_{part}' for v in virtual for part in ('data', 'idx', 'content', 'docsize', 'config')}
    for name, sql in tables:
        if name in shadow:
            continue
        if name not in existing:
            target.execute(sql)
            existing.add(name)
            if name in virtual:
                existing.update(s for s in shadow if s.startswith(name + '_'))
        cols = [c[1] for c in source.execute(f'PRAGMA table_info("{name}")')]
        rows = source.execute(f'SELECT * FROM "{name}"').fetchall()
        marks = ','.join('?' * len(cols))
        for start in range(0, len(rows), 200):
            target.executemany(f'INSERT OR REPLACE INTO "{name}" VALUES({marks})', rows[start:start + 200])
        target.commit()
        print(f'{name}: {len(rows)} rows')
    for sql, in source.execute("SELECT sql FROM sqlite_master WHERE type='index' AND sql IS NOT NULL"):
        target.execute(sql.replace('CREATE INDEX ', 'CREATE INDEX IF NOT EXISTS ', 1)
                       .replace('CREATE UNIQUE INDEX ', 'CREATE UNIQUE INDEX IF NOT EXISTS ', 1))
    # Report photos and avatars saved as files by older versions (already encrypted).
    target.execute('CREATE TABLE IF NOT EXISTS files(name TEXT PRIMARY KEY,data BLOB NOT NULL,created INTEGER NOT NULL)')
    copied = 0
    for sub, prefix in (('documents', ''), ('docs_avatars', 'docs_avatars/')):
        for f in sorted((folder / sub).glob('*')) if (folder / sub).is_dir() else []:
            if f.is_file() and not f.suffix:
                target.execute('INSERT OR REPLACE INTO files VALUES(?,?,?)',
                               (prefix + f.name, f.read_bytes(), int(f.stat().st_mtime)))
                copied += 1
    target.commit()
    print(f'files: {copied}')
    target.close()


if __name__ == '__main__':
    main(sys.argv[1])
