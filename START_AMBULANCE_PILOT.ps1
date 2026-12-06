# Med.ai ambulance pilot on this PC (owner's decision 2026-12-06: PC + Tailscale Funnel, ৳0).
# 1. First time only: backend\.venv\Scripts\python.exe backend\tools\pilot_setup.py  (save the printed keys OFF this PC)
# 2. Run this script and keep the window open. Turn the public address on separately (see AMBULANCE_OPERATIONS.md).
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot 'backend')
if (!(Test-Path -LiteralPath '.venv\Scripts\python.exe')) { throw 'The backend virtual environment is missing.' }
if (!(Test-Path -LiteralPath '.env.pilot')) { throw 'backend\.env.pilot is missing. Run backend\tools\pilot_setup.py first.' }
# Road distance (km) comes from local OSRM in WSL. Without it, straight-line distance is shown and labelled as such.
try { & (Join-Path $PSScriptRoot 'backend\tools\START_LOCAL_ROUTING.ps1') } catch { Write-Warning 'Local routing did not start; straight-line distance will be used.' }
# 127.0.0.1 only: the internet reaches it through Tailscale Funnel, never directly.
# Proxy headers from 127.0.0.1 are trusted so the server sees https and each user's own address (per-user rate limits).
& .\.venv\Scripts\python.exe -m uvicorn app.pilot_server:create --factory --host 127.0.0.1 --port 8020 `
    --proxy-headers --forwarded-allow-ips 127.0.0.1 --no-access-log
if ($LASTEXITCODE -ne 0) { throw 'The pilot server failed to start. Check the message above and whether port 8020 is in use.' }
