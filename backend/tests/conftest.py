import os

# Tests must never reach the real cloud database. load_env() (called by some
# modules) only fills variables that are unset, so blank values here win over
# the Turso settings in backend/.env.
for _name in ('MEDAI_TURSO_URL', 'MEDAI_TURSO_TOKEN'):
    os.environ[_name] = ''
