# Testing, Verification & Troubleshooting Guide for Bassam

This guide separates **automated laptop checks** (which run anytime with no phone or robot needed) from **live physical phone checks** (which verify real microphone speech, LAN Wi-Fi, and Android System WebView hardware).

---

## 1. Automated Laptop Checks vs. Physical Device Checks

| Check Type | Runs Without Phone? | Command / Location | What It Verifies |
|---|---|---|---|
| **Backend `pytest`** | Yes | `.\backend\.venv\Scripts\python.exe -m pytest -v` | Auth (`401`/`503`), command allowlist (`14` commands incl. `WAKE_UP`/`PICK_OBJECT`/`PLACE_OBJECT`/`SLEEP`), idempotency, faults, E-Stop/reset, bridge client/gate, timeout stop, EN/AR NLU, `/app`, `/ws/simulator`, `/visualizer`, URDF limits (`57` tests) |
| **Flutter Static Analysis** | Yes | `flutter analyze --suppress-analytics` | Zero Dart lints or type errors across `lib/`, `test/`, and `integration_test/` |
| **Flutter Unit & Widget Tests** | Yes | `flutter test -r expanded --suppress-analytics` | API client, interpreter, controller lifecycle, hardware/simulation mode UI, mocked WebView/speech flows (`18` tests) |
| **Android Debug APK Build** | Yes | `flutter build apk --debug --suppress-analytics` | Compiles `flutter_app/build/app/outputs/flutter-apk/app-debug.apk` cleanly on `C:` |
| **Live `uvicorn` + WebSocket Check** | Yes | Start `uvicorn` + browser `/visualizer` | Real HTTP server, offline Three.js assets, authenticated WebSocket updates |
| **Real Android Phone Voice & 3D Test** | **No** (Needs physical phone) | App on Xiaomi / Android handset + USB or LAN | Real microphone (`RECORD_AUDIO`), Google Speech `ar_EG` / `en_US`, hardware WebView WebGL, real Wi-Fi firewall |

---

## 2. Daily Commands Reference (Windows PowerShell)

### Run All Backend & Simulator Tests (`57` tests)
```powershell
Set-Location voice_robot_arm
.\backend\.venv\Scripts\python.exe -m pytest -v
```
Expected result: `57 passed` (note: a harmless third-party deprecation warning from Starlette/FastAPI TestClient may print).

### Run Flutter Analysis & Automated Unit/Widget Tests (`18` tests)
```powershell
Set-Location voice_robot_arm\flutter_app
flutter analyze --suppress-analytics
flutter test -r expanded --suppress-analytics
```
Expected result: `No issues found!` and `All tests passed!`.

### Build & Install an Updated Debug APK
```powershell
Set-Location voice_robot_arm\flutter_app
flutter build apk --debug --suppress-analytics
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" install -r ".\build\app\outputs\flutter-apk\app-debug.apk"
```

### Check Backend Logs & Live Android ADB Logs
- **Backend Logs:** Appear directly in the PowerShell terminal running `uvicorn` (including every REST request, WebSocket connection/disconnection, and error code, with Bearer tokens automatically redacted).
- **Android ADB Logs (Flutter + WebView Chromium + crashes):**
  ```powershell
  & "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" logcat -v time flutter:V chromium:W AndroidRuntime:E *:S
  ```

---

## 3. Feature-by-Feature Verification Recipes

### A. Test Authentication (`401` vs. `200`)
Start `uvicorn`, then test in a second PowerShell window without sending a token (should fail `401`) vs. with your `.env` token (note: read token safely into a PowerShell variable without printing it):
```powershell
# Expect 401 MISSING_AUTH_TOKEN:
try { Invoke-RestMethod http://127.0.0.1:8000/robot/status } catch { $_.Exception.Response.StatusCode.value__ }

# With token loaded safely in memory from .env:
$token = (Get-Content .env | Where-Object { $_ -match '^API_AUTH_TOKEN=' }) -replace '^API_AUTH_TOKEN=', ''
Invoke-RestMethod http://127.0.0.1:8000/robot/status -Headers @{ Authorization = "Bearer $token" } | ConvertTo-Json -Depth 4
```

### B. Test Simulator Commands, Duplicate Prevention (`request_id`), and Faults
```powershell
$headers = @{ Authorization = "Bearer $token"; "Content-Type" = "application/json" }
$rid = [guid]::NewGuid().ToString()

# First execution (returns COMPLETED, duplicate_replay = false)
$body1 = @{ command = "MOVE_LEFT"; parameters = @{}; language = "en"; request_id = $rid; source = "manual" } | ConvertTo-Json
Invoke-RestMethod -Method Post -Uri http://127.0.0.1:8000/command -Headers $headers -Body $body1

# Exact retry with SAME request_id (returns cached record with duplicate_replay = true; arm does NOT move twice!)
Invoke-RestMethod -Method Post -Uri http://127.0.0.1:8000/command -Headers $headers -Body $body1

# Reusing SAME request_id for a DIFFERENT command -> fails safely with HTTP 409 IDEMPOTENCY_CONFLICT
$body2 = @{ command = "MOVE_RIGHT"; parameters = @{}; language = "en"; request_id = $rid; source = "manual" } | ConvertTo-Json
try { Invoke-RestMethod -Method Post -Uri http://127.0.0.1:8000/command -Headers $headers -Body $body2 } catch { $_.Exception.Response.StatusCode.value__ }

# Reset simulator back to clean home state
Invoke-RestMethod -Method Post -Uri http://127.0.0.1:8000/simulator/reset -Headers $headers
```

### C. Test WebSocket & Three.js Visualizer
1. Start `uvicorn`.
2. Open `http://127.0.0.1:8000/visualizer` in your laptop browser.
3. Paste your `API_AUTH_TOKEN` into the bottom-left box and click **Connect**.
4. Send `MOVE_LEFT` via PowerShell or phone; verify the 3D arm rotates immediately without refreshing the browser tab.

### D. Diagnose Microphone & Arabic (`ar_EG`) Recognition on Phone
1. Ensure the Android device has **Google** (`com.google.android.googlequicksearchbox`) enabled with microphone access.
2. Inside the app, switch off **"Prefer offline recognition"** if Egyptian Arabic (`ar_EG`) errors with `language_not_supported` / `language_unavailable`—many phones require online Google speech servers for Egyptian Arabic.
3. If microphone permission was previously blocked, tap **Open App Settings** inside the red error banner on the Voice Control card and enable **Microphone**.

---

## 4. Troubleshooting Table

| Problem | Possible Cause | How to Verify | How to Fix |
|---|---|---|---|
| `python` launches Inkscape or complains about missing `fastapi` | Windows `PATH` hits another Python instead of `backend\.venv` | `where.exe python` vs. `.\backend\.venv\Scripts\python.exe --version` | Always use `.\backend\.venv\Scripts\python.exe` (or run `scripts\start_backend.ps1`). |
| `503 AUTH_NOT_CONFIGURED` | `.env` does not exist or `API_AUTH_TOKEN` is blank | `Test-Path .env` and inspect `GET http://127.0.0.1:8000/health` (`auth_configured: false`) | Copy `.env.example` to `.env`, generate a token with `secrets.token_urlsafe(32)`, set `API_AUTH_TOKEN=...`, and restart `uvicorn`. |
| `401 INVALID_AUTH_TOKEN` in app or WebSocket closes immediately | Phone token in Settings does not match `.env` | Test Settings with **Test Connection**; backend logs show `401 Unauthorized` | Re-enter the exact `API_AUTH_TOKEN` from `.env` in app Settings and tap **Save & Connect**. |
| Phone says `BACKEND_UNREACHABLE` over Wi-Fi | `uvicorn` started on `127.0.0.1` instead of `0.0.0.0`, Windows Firewall blocking TCP `8000` (`Public` Wi-Fi), or wrong laptop IP | Run `ipconfig`, `Get-NetConnectionProfile`, and open `http://<LAN-IP>:8000/health` in the phone browser | Switch Wi-Fi profile to **Private**, allow TCP port `8000` in Windows Firewall, start `uvicorn --host 0.0.0.0 --port 8000`, or use USB `adb reverse tcp:8000 tcp:8000`. |
| `Sim Stream` stays `Reconnecting...` or `Disconnected` | `uvicorn` stopped, Wi-Fi dropped, or token invalid for `/ws/simulator` | Check PowerShell terminal for `/ws/simulator` errors and tap **Reconnect** on the **3D Simulation** tab | Verify `uvicorn` is running, verify token matches `.env`, and tap **Reconnect**. |
| Empty or black 3D viewer in Android app (`Embedded 3D Viewer Failed to Load`) | Wrong URL/port in Settings, backend unreachable from phone, WebView HTTP blocked in a release APK, or WebView crashed | Check error message displayed on the dark card (e.g., `ERR_CONNECTION_REFUSED`, `ERR_CLEARTEXT_NOT_PERMITTED`, or `HTTP 4xx`) and run `adb logcat` (`chromium:W`) | Fix IP/port/firewall so `http://<IP>:8000/visualizer?embedded=1` loads cleanly; use **debug** APK for LAN HTTP or HTTPS for release builds. |
| `409 EMERGENCY_STOP_ACTIVE` rejects all moves | You pressed **EMERGENCY STOP** or sent `STOP`, latching E-Stop | `GET /robot/status` shows `emergency_stopped: true` | Tap **Reset Simulator E-Stop** / **Reset Robot E-Stop** (calls `POST /robot/estop/reset` while keeping pose), or use **Reset Simulator** on the 3D tab (`POST /simulator/reset`). |
| `INSTALL_FAILED_USER_RESTRICTED` on Xiaomi phone | Screen locked, **Install via USB** off in Developer Options, or 10-second prompt dismissed | `adb install` fails with `Install canceled by user` | Unlock phone, turn on **Developer options → Install via USB**, keep watching screen, and tap **Install / Allow** when prompted. |
| `flutter doctor` / Gradle warns or `D:` nearly full | Build files accidentally placed on `D:` (`2.96 GB` free) | `Get-PSDrive C, D` | Keep all workspace builds inside `voice_robot_arm`; never move files to `D:`. |
| Microphone says unsupported or offline Arabic fails | Android offline pack for `ar_EG` not installed on handset | Turn off `Prefer offline recognition` and retry with internet on | Disable **Prefer offline recognition**, check internet, or type in the manual fallback field below the transcript box. |
