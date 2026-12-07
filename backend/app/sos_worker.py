"""Independently process driver timeouts and a private idempotent SMS gateway."""
import asyncio
import logging
import os
import time
from urllib.parse import urlsplit

import httpx

from .core import now, uid
from .sos_dispatch import enabled, event, expire, init, purge_old_trips
from .sos_push import push_once
from . import sos_autopilot


_last_purge=0


def run_once(store, send=None, *, sandbox=False):
    global _last_purge
    live=not sandbox and enabled()
    t=now()
    with store.db() as db:
        db.execute('BEGIN IMMEDIATE')
        expire(db, store, sandbox or live)
        if t-_last_purge>=3600:  # 90-day retention, checked once an hour
            purge_old_trips(db, t)
            _last_purge=t
        db.execute('DELETE FROM sos_gps WHERE recorded<?',(t-180,))
        db.execute("UPDATE sos_outbox SET state='failed',lease=NULL WHERE state IN ('queued','leased') AND tries>=4 AND ready<=?",(t,))
        row=db.execute("""SELECT o.* FROM sos_outbox o JOIN sos_assignments a ON a.id=o.id
                          JOIN sos_requests r ON r.id=a.request_id
                          WHERE o.state IN ('queued','leased') AND o.ready<=? AND o.tries<4
                          AND a.active=1 AND r.status='awaiting_driver' AND r.deadline>?
                          ORDER BY o.ready LIMIT 1""",(t,t)).fetchone() if live else None
        if not row: return False
        lease=uid()
        db.execute("UPDATE sos_outbox SET state='leased',tries=tries+1,ready=?,lease=? WHERE id=?",(t+20,lease,row['id']))
        recipient=store.decrypt(row['payload'])['to']
    # Do not include patient details or bearer tokens in the SMS. A cancellation
    # can race an in-flight SMS; the login portal only shows active work.
    base=os.environ['MEDAI_SOS_PUBLIC_BASE_URL'].rstrip('/')
    attempt=row['id']
    try:
        (send or send_gateway)(recipient,f'Med.ai: sign in to review your time-limited dispatch offer: {base}/sos/portal#offer={attempt}',attempt)
        ok=True
    except Exception:
        ok=False
    with store.db() as db:
        db.execute('BEGIN IMMEDIATE')
        tries=row['tries']+1
        state='submitted_to_gateway' if ok else 'failed' if tries>=4 else 'queued'
        result=db.execute("UPDATE sos_outbox SET state=?,lease=NULL,ready=? WHERE id=? AND state='leased' AND lease=?",
                          (state,now()+min(30,2**tries),attempt,lease))
        if result.rowcount:
            request=db.execute('SELECT request_id FROM sos_assignments WHERE id=?',(attempt,)).fetchone()
            event(db,'worker',request['request_id'],'sms.'+state)
    return True


def send_gateway(to,text,key):
    url=os.environ['MEDAI_SOS_SMS_URL']
    parts=urlsplit(url)
    if parts.scheme!='https' or not parts.hostname or parts.username or parts.password:
        raise ValueError('The SMS adapter must be an HTTPS endpoint.')
    response=httpx.post(url,json={'to':to,'text':text},
        headers={'Authorization':'Bearer '+os.environ['MEDAI_SOS_SMS_TOKEN'],'Idempotency-Key':key},
        timeout=8, follow_redirects=False)
    response.raise_for_status()
    if response.json().get('accepted') is not True:
        raise ValueError('Gateway did not accept the message.')


async def serve(store, *, sandbox=False):
    while True:
        try:
            await asyncio.to_thread(run_once, store, sandbox=sandbox)
        except Exception:
            logging.getLogger(__name__).error('SOS worker iteration failed')
        try:
            if sandbox or enabled():
                await asyncio.to_thread(sos_autopilot.run_once, store, sandbox=sandbox)
        except Exception:
            logging.getLogger(__name__).error('SOS autopilot iteration failed')
        try:
            # Free Web Push alerts run in the sandbox and live alike.
            while await asyncio.to_thread(push_once, store):
                pass
        except Exception:
            logging.getLogger(__name__).error('SOS worker iteration failed')
        await asyncio.sleep(2)


if __name__=='__main__':
    from .sos_admin import open_store
    store=open_store()
    init(store)
    while True:
        run_once(store)
        if enabled():
            sos_autopilot.run_once(store)
        while push_once(store):
            pass
        time.sleep(2)
