import sqlite3
import sys
from pathlib import Path

import pytest
from cryptography.fernet import Fernet

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'tools'))
import backup  # noqa: E402


def make_data(folder):
    folder.mkdir()
    (folder / 'documents').mkdir()
    (folder / 'documents' / 'a.bin').write_bytes(b'encrypted document')
    db = sqlite3.connect(folder / 'medai.db')
    db.execute('PRAGMA journal_mode=WAL')
    db.execute('CREATE TABLE users(id TEXT)')
    db.execute('CREATE TABLE sos_requests(id TEXT)')
    db.executemany('INSERT INTO users VALUES(?)', [('u1',), ('u2',)])
    db.commit()
    return db  # left open, like a running server


def test_backup_verifies_and_restores_into_a_new_folder(tmp_path, monkeypatch):
    monkeypatch.setenv('MEDAI_BACKUP_KEY', Fernet.generate_key().decode())
    live = make_data(tmp_path / 'data')
    out = tmp_path / 'backups'
    name, counts, _ = backup.backup(tmp_path / 'data', out, keep=14)
    live.close()
    assert counts['users'] == 2 and counts['sos_requests'] == 0 and counts['sos_orgs'] is None
    assert b'u1' not in name.read_bytes()  # encrypted
    target = tmp_path / 'restored'
    backup.unpack(name, target)
    assert backup.check(target)['users'] == 2
    assert (target / 'documents' / 'a.bin').read_bytes() == b'encrypted document'


def test_wrong_key_is_refused(tmp_path, monkeypatch):
    monkeypatch.setenv('MEDAI_BACKUP_KEY', Fernet.generate_key().decode())
    make_data(tmp_path / 'data').close()
    name, _, _ = backup.backup(tmp_path / 'data', tmp_path / 'b', keep=14)
    monkeypatch.setenv('MEDAI_BACKUP_KEY', Fernet.generate_key().decode())
    with pytest.raises(SystemExit, match='Wrong backup key'):
        backup.verify(name)


def test_old_backups_are_pruned_after_a_good_one(tmp_path, monkeypatch):
    monkeypatch.setenv('MEDAI_BACKUP_KEY', Fernet.generate_key().decode())
    make_data(tmp_path / 'data').close()
    out = tmp_path / 'b'
    out.mkdir()
    for day in range(1, 5):
        (out / f'medai-2026010{day}-000000.backup').write_bytes(b'old')
    _, _, removed = backup.backup(tmp_path / 'data', out, keep=2)
    assert removed == 3
    assert len(list(out.glob('*.backup'))) == 2
