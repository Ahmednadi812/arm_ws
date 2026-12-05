<#
.SYNOPSIS
    Starts the VoiceRobotArm FastAPI backend and 5-DOF software simulator safely.
    - Never creates/overwrites .env or generates ephemeral secrets automatically.
    - Never prints API_AUTH_TOKEN.
    - Refuses to activate real hardware mode; keeps simulation mode active.
    - Binds to 127.0.0.1 by default (use -Lan explicitly for Private Wi-Fi phone access).
#>
[CmdletBinding()]
param(
    [switch]$Lan,
    [int]$Port = 8000,
    [switch]$DryRun
)

$ErrorActionPreference = "Stop"

$ProjectRoot = Split-Path -Parent $PSScriptRoot
$BackendDir = Join-Path $ProjectRoot "backend"
$VenvPython = Join-Path $BackendDir ".venv\Scripts\python.exe"
$EnvFile = Join-Path $ProjectRoot ".env"

if (-not (Test-Path $VenvPython)) {
    Write-Host "ERROR: Virtual environment python not found at: $VenvPython" -ForegroundColor Red
    Write-Host "Check docs\USER_START_HERE.md Section 2.1."
    exit 1
}

if (-not (Test-Path $EnvFile)) {
    Write-Host "ERROR: Missing .env file at: $EnvFile" -ForegroundColor Red
    Write-Host "First-time setup commands:" -ForegroundColor Yellow
    Write-Host "  1. Copy-Item `"$ProjectRoot\.env.example`" `"$EnvFile`""
    Write-Host "  2. Generate a private token:"
    Write-Host "     `"$VenvPython`" -c `"import secrets; print(secrets.token_urlsafe(32))`""
    Write-Host "  3. Paste it into API_AUTH_TOKEN=... inside .env and re-run this script."
    exit 1
}

$envLines = Get-Content $EnvFile -ErrorAction Stop
$tokenLine = ($envLines | Where-Object { $_ -match '^\s*API_AUTH_TOKEN\s*=' } | Select-Object -Last 1)
$modeLine = ($envLines | Where-Object { $_ -match '^\s*ROBOT_ADAPTER_MODE\s*=' } | Select-Object -Last 1)
$hwLine = ($envLines | Where-Object { $_ -match '^\s*ENABLE_HARDWARE_MODE\s*=' } | Select-Object -Last 1)

$tokenVal = if ($tokenLine) { ($tokenLine -replace '^\s*API_AUTH_TOKEN\s*=\s*', '').Trim() } else { "" }
$modeVal = if ($modeLine) { ($modeLine -replace '^\s*ROBOT_ADAPTER_MODE\s*=\s*', '').Trim().ToLower() } else { "simulator" }
$hwVal = if ($hwLine) { ($hwLine -replace '^\s*ENABLE_HARDWARE_MODE\s*=\s*', '').Trim().ToLower() } else { "false" }

if ([string]::IsNullOrWhiteSpace($tokenVal) -or
    $tokenVal -eq "replace-with-a-strong-random-token" -or
    $tokenVal -eq "PASTE_YOUR_PRIVATE_TOKEN_HERE") {
    Write-Host "ERROR: API_AUTH_TOKEN in .env is blank or still uses the example placeholder." -ForegroundColor Red
    Write-Host "Generate a secure token once:" -ForegroundColor Yellow
    Write-Host "  `"$VenvPython`" -c `"import secrets; print(secrets.token_urlsafe(32))`""
    Write-Host "Save it into $EnvFile (API_AUTH_TOKEN=...) and enter the same token in Android Settings."
    exit 1
}

if ($hwVal -eq "true" -or $modeVal -ne "simulator") {
    Write-Host "SAFETY BLOCK: Real hardware mode is disabled in this handover release." -ForegroundColor Red
    Write-Host "Set ROBOT_ADAPTER_MODE=simulator and ENABLE_HARDWARE_MODE=false in $EnvFile before starting."
    exit 1
}

$BindHost = if ($Lan) { "0.0.0.0" } else { "127.0.0.1" }

Write-Host "=== Starting VoiceRobotArm Simulation Server ===" -ForegroundColor Cyan
Write-Host "Mode:          SIMULATION (LightweightRobotSimulator)"
Write-Host "Bind Address:  http://${BindHost}:${Port}"
Write-Host "Health URL:    http://127.0.0.1:${Port}/health"
Write-Host "3D Visualizer: http://127.0.0.1:${Port}/visualizer"
Write-Host "API Docs:      http://127.0.0.1:${Port}/docs"

if ($Lan) {
    $wifiIps = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
        Where-Object { $_.InterfaceAlias -match 'Wi-Fi' -and $_.IPAddress -notlike '169.254.*' } |
        Select-Object -ExpandProperty IPAddress
    if ($wifiIps) {
        Write-Host ("Phone LAN IP:  " + ($wifiIps -join ", ") + " (Port $Port)") -ForegroundColor Green
    }
    $publicWifi = Get-NetConnectionProfile -ErrorAction SilentlyContinue |
        Where-Object { $_.InterfaceAlias -match 'Wi-Fi' -and $_.NetworkCategory -ne 'Private' }
    if ($publicWifi) {
        Write-Host "WARNING: Your Wi-Fi profile is Public. Windows Firewall may block phone traffic, and you must NEVER expose this backend on public Wi-Fi." -ForegroundColor Yellow
    }
} else {
    Write-Host "Localhost only: Use browser on laptop or USB 'adb reverse tcp:$Port tcp:$Port'. Pass -Lan only on a trusted Private Wi-Fi network."
}

if ($DryRun) {
    Write-Host "[DryRun] Validation passed; uvicorn not started." -ForegroundColor Green
    exit 0
}

Write-Host "Press Ctrl+C to stop the server cleanly.`n"
Set-Location $BackendDir
& $VenvPython -m uvicorn app.main:app --host $BindHost --port $Port
exit $LASTEXITCODE
