$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot 'backend')
if (!(Test-Path -LiteralPath '.venv\Scripts\python.exe')) {
    throw 'The existing backend virtual environment is missing. Install backend requirements before starting.'
}
& .\.venv\Scripts\python.exe -m uvicorn app.ambulance_integrated_server:create --factory --host 127.0.0.1 --port 8000 --no-access-log
if ($LASTEXITCODE -ne 0) { throw 'The SOS sandbox failed to start. Check the message above and whether port 8000 is already occupied.' }
