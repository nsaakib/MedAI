"""Make a libsql (Turso) connection behave like the sqlite3 one the app was written for.

The rest of the backend uses sqlite3 conventions: rows readable by column name
(``row['id']``, ``dict(row)``), ``sqlite3.IntegrityError`` on duplicate keys,
``rowcount`` and iteration over a cursor. libsql has none of the row helpers and
raises plain ValueError, so this thin wrapper restores them. With no Turso
settings the app keeps using the standard sqlite3 module unchanged.

Environment:
  MEDAI_TURSO_URL     libsql://<db>-<org>.turso.io   (enables Turso)
  MEDAI_TURSO_TOKEN   database auth token
  MEDAI_DB_DRIVER     'libsql' to use libsql on a local file (tests only)
"""
import os
import sqlite3
import threading
import time


def turso_settings():
    url = os.getenv('MEDAI_TURSO_URL', '').strip()
    token = os.getenv('MEDAI_TURSO_TOKEN', '').strip()
    if url and _under_pytest() and os.getenv('MEDAI_ALLOW_CLOUD_TESTS') != '1':
        raise RuntimeError('Refusing to use the Turso database from tests.')
    if url and not url.startswith(('libsql://', 'https://')):
        raise RuntimeError('MEDAI_TURSO_URL must start with libsql:// or https://')
    return (url, token) if url else None


def _under_pytest():
    return 'PYTEST_CURRENT_TEST' in os.environ


def use_libsql():
    return bool(turso_settings()) or os.getenv('MEDAI_DB_DRIVER', '').strip().lower() == 'libsql'


class Row:
    """Read-only row like sqlite3.Row: index by position or column name."""
    __slots__ = ('_keys', '_values', '_index')

    def __init__(self, keys, index, values):
        self._keys, self._index, self._values = keys, index, tuple(values)

    def keys(self):
        return list(self._keys)

    def __getitem__(self, key):
        if isinstance(key, (int, slice)):
            return self._values[key]
        try:
            return self._values[self._index[key]]
        except KeyError:
            raise IndexError(f'No item with that key: {key}') from None

    def __iter__(self):
        return iter(self._values)

    def __len__(self):
        return len(self._values)

    def __eq__(self, other):
        return isinstance(other, Row) and self._keys == other._keys and self._values == other._values

    def __repr__(self):
        return f'Row({dict(zip(self._keys, self._values))!r})'


def _translate(error):
    text = str(error)
    lower = text.lower()
    if any(k in lower for k in ('unique constraint', 'foreign key constraint', 'not null constraint',
                                'check constraint', 'primary key', 'constraint failed')):
        return sqlite3.IntegrityError(text)
    if 'database is locked' in lower or 'busy' in lower:
        return sqlite3.OperationalError(text)
    return sqlite3.OperationalError(text)


class Cursor:
    def __init__(self, cursor):
        self._c = cursor
        desc = cursor.description or ()
        self._keys = tuple(d[0] for d in desc)
        self._index = {k: i for i, k in enumerate(self._keys)}

    def _row(self, values):
        return None if values is None else Row(self._keys, self._index, values)

    @property
    def description(self):
        return self._c.description

    @property
    def rowcount(self):
        return self._c.rowcount

    @property
    def lastrowid(self):
        return self._c.lastrowid

    def fetchone(self):
        return self._row(self._c.fetchone())

    def fetchall(self):
        return [self._row(v) for v in self._c.fetchall()]

    def fetchmany(self, size=1):
        return [self._row(v) for v in self._c.fetchmany(size)]

    def __iter__(self):
        return iter(self.fetchall())


# Turso cancels one of two write transactions that overlap ("stream was idle
# for too long"). The server runs as one process, so writes are queued here:
# a connection takes this lock at its first write and holds it until commit,
# rollback or close. Reads never wait.
_WRITE_LOCK = threading.RLock()
_WRITE_WORDS = ('BEGIN', 'INSERT', 'UPDATE', 'DELETE', 'REPLACE', 'CREATE', 'DROP', 'ALTER')
WRITE_WAIT_SECONDS = 30


class Connection:
    row_factory = None  # accepted and ignored: rows are always Row objects

    def __init__(self, raw):
        self._raw = raw
        self._holding = False

    def _take_write_lock(self, sql):
        if self._holding:
            return
        head = sql.lstrip()[:7].upper()
        if head.startswith(_WRITE_WORDS):
            if not _WRITE_LOCK.acquire(timeout=WRITE_WAIT_SECONDS):
                raise sqlite3.OperationalError('database is busy; try again')
            self._holding = True

    def _release_write_lock(self):
        if self._holding:
            self._holding = False
            _WRITE_LOCK.release()

    def execute(self, sql, params=()):
        args = tuple(params) if isinstance(params, list) else params
        self._take_write_lock(sql)
        # Starting a write transaction can meet another writer: wait and retry
        # (up to ~15 s) instead of failing, as sqlite3's timeout does.
        retry = sql.lstrip()[:5].upper() == 'BEGIN'
        delay, waited = 0.02, 0.0
        while True:
            try:
                return Cursor(self._raw.execute(sql, args))
            except ValueError as e:
                lower = str(e).lower()
                if retry and ('locked' in lower or 'busy' in lower) and waited < 15:
                    time.sleep(delay)
                    waited += delay
                    delay = min(delay * 2, 0.5)
                    continue
                raise _translate(e) from e

    def executemany(self, sql, seq):
        self._take_write_lock(sql)
        try:
            return Cursor(self._raw.executemany(sql, [tuple(p) for p in seq]))
        except ValueError as e:
            raise _translate(e) from e

    def executescript(self, script):
        self._take_write_lock('CREATE')
        try:
            self._raw.executescript(script)
        except ValueError as e:
            raise _translate(e) from e

    @property
    def in_transaction(self):
        return self._raw.in_transaction

    def commit(self):
        try:
            self._raw.commit()
        except ValueError as e:
            raise _translate(e) from e
        finally:
            self._release_write_lock()

    def rollback(self):
        try:
            self._raw.rollback()
        except ValueError:
            pass
        finally:
            self._release_write_lock()

    def close(self):
        try:
            self._raw.close()
        finally:
            self._release_write_lock()


def connect(local_path):
    import libsql  # only needed when Turso is configured
    settings = turso_settings()
    if settings:
        url, token = settings
        return Connection(libsql.connect(url, auth_token=token))
    raw = libsql.connect(str(local_path))
    raw.execute('PRAGMA busy_timeout=15000')   # wait for a lock like sqlite3's timeout=15
    return Connection(raw)
