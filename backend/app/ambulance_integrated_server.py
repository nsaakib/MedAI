"""Start the existing sandbox, preserving its account database and keys."""
from pathlib import Path

def create():
    from .manage import load_env
    load_env()
    if not (Path.cwd()/'sos-local-sandbox'/'sandbox.key').is_file():
        raise RuntimeError('Existing sandbox key missing. Start from D:\\med_ai_flutter\\backend; do not initialize a new account database.')
    from .sos_sandbox import create_sandbox
    return create_sandbox()
