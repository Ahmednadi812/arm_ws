<#
.SYNOPSIS
    Read-only health and authentication verification against a running VoiceRobotArm backend.
    Never executes robot commands and never prints the API_AUTH_TOKEN.
#>
[CmdletBinding()]
param(
    [string]$HostAddress = "127.0.0.1",
    [int]$Port = 8000
)

$ErrorActionPreference = "Stop"

$ProjectRoot = Split-Path -Parent $PSScriptRoot
$EnvFile = Join-Path $ProjectRoot ".env"
$BaseUrl = "http://${HostAddress}:${Port}"

Write-Host "=== VoiceRobotArm Backend Connection Check ($BaseUrl) ===" -ForegroundColor Cyan

# 1. Public /health liveness check
try {
    $health = Invoke-RestMethod -Method Get -Uri "$BaseUrl/health" -TimeoutSec 5
} catch {
    Write-Host "FAILED: Could not reach $BaseUrl/health" -ForegroundColor Red
    Write-Host "Reason: $($_.Exception.Message)"
    Write-Host "Check that uvicorn is running, HostAddress ($HostAddress) is right, and Windows Firewall allows port $Port if remote."
    exit 1
}

Write-Host ("[OK] /health: status={0}, mode={1}, is_simulated={2}, adapter={3}, auth_configured={4}" -f `
    $health.status, $health.execution_mode, $health.is_simulated, $health.robot_adapter, $health.auth_configured) -ForegroundColor Green

if (-not (Test-Path $EnvFile)) {
    Write-Host "[INFO] .env not found locally; skipping authenticated /robot/status read-only check." -ForegroundColor Yellow
    exit 0
}

$tokenLine = (Get-Content $EnvFile | Where-Object { $_ -match '^\s*API_AUTH_TOKEN\s*=' } | Select-Object -Last 1)
$tokenVal = if ($tokenLine) { ($tokenLine -replace '^\s*API_AUTH_TOKEN\s*=\s*', '').Trim() } else { "" }

if ([string]::IsNullOrWhiteSpace($tokenVal) -or
    $tokenVal -eq "replace-with-a-strong-random-token" -or
    $tokenVal -eq "PASTE_YOUR_PRIVATE_TOKEN_HERE") {
    Write-Host "[WARN] API_AUTH_TOKEN in .env is blank/placeholder; cannot test authenticated /robot/status." -ForegroundColor Yellow
    exit 1
}

# 2. Read-only authenticated /robot/status check (token kept only in header, never printed)
try {
    $robotStatus = Invoke-RestMethod -Method Get -Uri "$BaseUrl/robot/status" -Headers @{ Authorization = "Bearer $tokenVal" } -TimeoutSec 5
    $jointCount = if ($robotStatus.joint_states) { $robotStatus.joint_states.Count } else { 0 }
    Write-Host ("[OK] /robot/status (authenticated): connected={0}, motion={1}, gripper={2}, e_stop={3}, joints={4}" -f `
        $robotStatus.connected, $robotStatus.motion_state, $robotStatus.gripper_state, $robotStatus.emergency_stopped, $jointCount) -ForegroundColor Green
    exit 0
} catch {
    $code = $_.Exception.Response.StatusCode.value__
    Write-Host "FAILED: /robot/status returned HTTP $code" -ForegroundColor Red
    Write-Host "Verify that the API_AUTH_TOKEN in .env matches the running uvicorn server process."
    exit 1
}
