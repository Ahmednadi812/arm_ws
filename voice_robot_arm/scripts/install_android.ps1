<#
.SYNOPSIS
    Installs the built VoiceRobotArm Android debug APK onto an authorized USB device
    (preserving app data/settings when upgrading a matching debug APK) and optionally
    forwards port 8000 over USB (adb reverse).
#>
[CmdletBinding()]
param(
    [switch]$ReversePort,
    [int]$Port = 8000,
    [string]$DeviceSerial = ""
)

$ErrorActionPreference = "Stop"

$ProjectRoot = Split-Path -Parent $PSScriptRoot
$AdbCmd = Get-Command adb -ErrorAction SilentlyContinue
$AdbExe = if ($AdbCmd) { $AdbCmd.Source } else { Join-Path $env:LOCALAPPDATA "Android\Sdk\platform-tools\adb.exe" }
$ApkPath = Join-Path $ProjectRoot "flutter_app\build\app\outputs\flutter-apk\app-debug.apk"

if (-not (Test-Path $AdbExe)) {
    Write-Host "ERROR: adb.exe not found at $AdbExe" -ForegroundColor Red
    exit 1
}

if (-not (Test-Path $ApkPath)) {
    Write-Host "ERROR: Debug APK not found at $ApkPath" -ForegroundColor Red
    Write-Host "Build it first from $ProjectRoot\flutter_app:" -ForegroundColor Yellow
    Write-Host "  flutter build apk --debug --suppress-analytics"
    exit 1
}

$devicesOut = & $AdbExe devices
$authorized = @()
foreach ($line in $devicesOut) {
    if ($line -match '^(\S+)\s+device$') {
        $authorized += $Matches[1]
    }
}

if ($authorized.Count -eq 0) {
    Write-Host "ERROR: No authorized Android device detected via USB." -ForegroundColor Red
    Write-Host "Connect your phone via USB, enable Developer Options -> USB Debugging, and tap Allow on the phone prompt."
    exit 1
}

$target = if ([string]::IsNullOrWhiteSpace($DeviceSerial)) { $authorized[0] } else { $DeviceSerial }
if ($authorized -notcontains $target) {
    Write-Host "ERROR: Device '$target' is not connected in 'device' state. Connected: $($authorized -join ', ')" -ForegroundColor Red
    exit 1
}

Write-Host "Target Android device: $target" -ForegroundColor Cyan
if ($ReversePort) {
    Write-Host "Setting up USB tunnel: adb reverse tcp:$Port tcp:$Port ..."
    & $AdbExe -s $target reverse "tcp:$Port" "tcp:$Port"
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

Write-Host "Installing APK (keeping app settings): $ApkPath"
Write-Host "NOTE: On Xiaomi/MIUI/HyperOS phones, keep screen unlocked and tap Install/Allow within ~10s if prompted." -ForegroundColor Yellow
& $AdbExe -s $target install -r $ApkPath
if ($LASTEXITCODE -ne 0) {
    Write-Host "Install did not complete (exit code $LASTEXITCODE). If you saw INSTALL_FAILED_USER_RESTRICTED, enable Developer Options -> Install via USB and tap Allow on the phone screen." -ForegroundColor Red
    exit $LASTEXITCODE
}

Write-Host "[OK] App installed on $target." -ForegroundColor Green
exit 0
