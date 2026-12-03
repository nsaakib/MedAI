# Starts free local road routing (OSRM in WSL Ubuntu) for Med.ai development.
# Run once after backend/tools/osrm_local.sh setup has prepared the map.
# WSL powers Ubuntu off when no Windows session is attached, so a hidden
# session is kept open. Close it from Task Manager (wsl.exe) or run: wsl --terminate Ubuntu
$ErrorActionPreference = 'Stop'
$env:WSL_UTF8 = 1
Start-Process wsl.exe -ArgumentList '-d', 'Ubuntu', '-u', 'root', '--', 'bash', '-c', 'exec sleep infinity' -WindowStyle Hidden
wsl.exe -d Ubuntu -u root -- bash /mnt/d/med_ai_flutter/backend/tools/osrm_local.sh start
Write-Host ''
Write-Host 'Start the backend with: $env:MEDAI_SOS_SANDBOX_ROUTING_URL = "http://127.0.0.1:5000"'
