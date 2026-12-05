<#
.SYNOPSIS
    Verifies VoiceRobotArm laptop prerequisites, simulator config, and Android tools.
    Never prints API tokens, never modifies .env, and never enables hardware mode.
#>
[CmdletBinding()]
param()

$ErrorActionPreference = "Stop"

$ProjectRoot = Split-Path -Parent $PSScriptRoot
$VenvPython = Join-Path $ProjectRoot "backend\.venv\Scripts\python.exe"
$EnvFile = Join-Path $ProjectRoot ".env"
$EnvExample = Join-Path $ProjectRoot ".env.example"
$FlutterCmd = Get-Command flutter -ErrorAction SilentlyContinue
$AdbCmd = Get-Command adb -ErrorAction SilentlyContinue
$AdbExe = if ($AdbCmd) { $AdbCmd.Source } else { Join-Path $env:LOCALAPPDATA "Android\Sdk\platform-tools\adb.exe" }
$ApkPath = Join-Path $ProjectRoot "flutter_app\build\app\outputs\flutter-apk\app-debug.apk"

function Write-Check {
    param([string]$Label, [bool]$Ok, [string]$Details)
    if ($Ok) {
        Write-Host "[OK]   ${Label}: $Details" -ForegroundColor Green
    } else {
        Write-Host "[WARN] ${Label}: $Details" -ForegroundColor Yellow
    }
}

Write-Host "=== VoiceRobotArm Environment Check ===" -ForegroundColor Cyan
Write-Host "Workspace: $ProjectRoot"

$allReady = $true

# 1. Python virtual environment
if (Test-Path $VenvPython) {
    $pyVer = (& $VenvPython --version 2>&1) -join " "
    Write-Check "Backend Python (.venv)" $true $pyVer
} else {
    Write-Check "Backend Python (.venv)" $false "Missing $VenvPython"
    $allReady = $false
}

# 2. .env & safe configuration check (never prints API_AUTH_TOKEN)
if (Test-Path $EnvFile) {
    $envLines = Get-Content $EnvFile -ErrorAction SilentlyContinue
    $tokenLine = ($envLines | Where-Object { $_ -match '^\s*API_AUTH_TOKEN\s*=' } | Select-Object -Last 1)
    $modeLine = ($envLines | Where-Object { $_ -match '^\s*ROBOT_ADAPTER_MODE\s*=' } | Select-Object -Last 1)
    $hwLine = ($envLines | Where-Object { $_ -match '^\s*ENABLE_HARDWARE_MODE\s*=' } | Select-Object -Last 1)

    $tokenVal = if ($tokenLine) { ($tokenLine -replace '^\s*API_AUTH_TOKEN\s*=\s*', '').Trim() } else { "" }
    $modeVal = if ($modeLine) { ($modeLine -replace '^\s*ROBOT_ADAPTER_MODE\s*=\s*', '').Trim().ToLower() } else { "simulator" }
    $hwVal = if ($hwLine) { ($hwLine -replace '^\s*ENABLE_HARDWARE_MODE\s*=\s*', '').Trim().ToLower() } else { "false" }

    $tokenValid = -not [string]::IsNullOrWhiteSpace($tokenVal) -and
        $tokenVal -ne "replace-with-a-strong-random-token" -and
        $tokenVal -ne "PASTE_YOUR_PRIVATE_TOKEN_HERE"

    Write-Check ".env File" $true "Present ($EnvFile)"
    if ($tokenValid) {
        Write-Check "API_AUTH_TOKEN" $true "Configured (hidden for security, length $($tokenVal.Length))"
    } else {
        Write-Check "API_AUTH_TOKEN" $false "Blank or placeholder. Generate one with: $VenvPython -c `"import secrets; print(secrets.token_urlsafe(32))`""
        $allReady = $false
    }

    $simSafe = ($modeVal -eq "simulator") -and ($hwVal -ne "true")
    Write-Check "Simulation Mode" $simSafe "ROBOT_ADAPTER_MODE=$modeVal, ENABLE_HARDWARE_MODE=$hwVal"
    if (-not $simSafe) { $allReady = $false }
} else {
    Write-Check ".env File" $false "Not created yet. Copy $EnvExample to $EnvFile and set API_AUTH_TOKEN."
    $allReady = $false
}

# 3. Flutter SDK check
if ($FlutterCmd) {
    Write-Check "Flutter SDK" $true $FlutterCmd.Source
} else {
    Write-Check "Flutter SDK" $false "flutter not found in PATH; install or add Flutter SDK bin/ to PATH."
}

# 4. Android Debug APK
if (Test-Path $ApkPath) {
    $apkItem = Get-Item $ApkPath
    $sizeMb = [math]::Round($apkItem.Length / 1MB, 2)
    Write-Check "Android Debug APK" $true "$ApkPath ($sizeMb MB)"
} else {
    Write-Check "Android Debug APK" $false "Not built yet. Run flutter build apk --debug in flutter_app/"
}

# 5. ADB & Connected Phone
if (Test-Path $AdbExe) {
    $adbLines = (& $AdbExe devices) | Select-String -Pattern "\tdevice$"
    if ($adbLines) {
        Write-Check "Android ADB Device" $true (($adbLines | ForEach-Object { $_.Line }) -join "; ")
    } else {
        Write-Check "Android ADB Device" $false "adb works, but no authorized USB phone is currently attached."
    }
} else {
    Write-Check "Android ADB" $false "adb.exe not found at $AdbExe"
}

# 6. Laptop Wi-Fi & Firewall Profile
$wifiIps = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
    Where-Object { $_.InterfaceAlias -match 'Wi-Fi' -and $_.IPAddress -notlike '169.254.*' } |
    ForEach-Object { "$($_.InterfaceAlias): $($_.IPAddress)" }
if ($wifiIps) {
    Write-Check "Laptop Wi-Fi IPv4" $true ($wifiIps -join ", ")
} else {
    Write-Check "Laptop Wi-Fi IPv4" $false "No Wi-Fi IPv4 address found (USB adb reverse still works)."
}

$wifiProfiles = Get-NetConnectionProfile -ErrorAction SilentlyContinue | Where-Object { $_.InterfaceAlias -match 'Wi-Fi' }
foreach ($p in $wifiProfiles) {
    $isPrivate = ($p.NetworkCategory -eq "Private")
    Write-Check "Wi-Fi Network Profile" $isPrivate "$($p.InterfaceAlias) is $($p.NetworkCategory) (Private recommended for local LAN testing)"
}

if ($allReady) {
    Write-Host "`nEnvironment looks ready for simulation!" -ForegroundColor Green
    exit 0
} else {
    Write-Host "`nReview the [WARN] items above before starting." -ForegroundColor Yellow
    exit 1
}
