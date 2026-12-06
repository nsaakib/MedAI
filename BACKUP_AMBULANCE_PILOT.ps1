# Daily encrypted backup of the ambulance pilot, verified after writing; keeps the last 14.
# Copy the backups folder somewhere OFF this PC regularly (USB drive or your Google Drive folder).
param([string]$Out = (Join-Path $PSScriptRoot 'backend\pilot-backups'))
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot 'backend')
& .\.venv\Scripts\python.exe tools\backup.py backup --data pilot-data --out $Out --keep 14
if ($LASTEXITCODE -ne 0) { throw 'Backup FAILED. Check the message above.' }
