# User Start Here — Complete First-Time Setup & Daily Testing Guide

Follow this guide step by step the first time you open **VoiceRobotArm**, and use Sections 2.4–2.7 whenever you want to run and test the simulator and Android app yourself.

> **Workspace:** `voice_robot_arm`
> **Active Mode:** Simulation Only (`ROBOT_ADAPTER_MODE=simulator`, `ENABLE_HARDWARE_MODE=false`)

---

## 2.1 Prerequisites

### Required Software & Verified Workspace Versions

| Tool | Purpose | Verified in This Workspace | Do You Need to Install Anything New? |
|---|---|---|---|
| **Python (`3.11`)** | Runs FastAPI, the simulator, and backend tests inside `backend\.venv` | `Python 3.11.17` (`.\backend\.venv\Scripts\python.exe`) | Already set up |
| **Flutter SDK & Dart** | Analyzes, tests, and builds the Android app | `Flutter 3.47.9` / `Dart 3.13.7` at `<FLUTTER_SDK>` *(leave untouched on D:)* | Already set up |
| **Android SDK & Platform Tools (`adb`)** | Builds Android APKs and connects your Android phone over USB | `platforms`: `android-34..37`, `build-tools`: `35.0.0..36.1.0`, `adb` in `%LOCALAPPDATA%\Android\Sdk\platform-tools` | Already set up |
| **Physical Android Phone** | Runs the APK, microphone voice capture, and live 3D WebView | Tested device detected: Xiaomi `<ANDROID_DEVICE_MODEL>` (Android `15`) | Optional unless testing on phone |
| **Modern Desktop Browser** | Opens the standalone Three.js 3D visualizer and FastAPI Swagger docs on your laptop | Edge / Chrome | Already on Windows |

### What You Do NOT Need

Do **not** install Ubuntu, WSL ROS 2, ROS 2 Windows, Gazebo, Docker Desktop, Visual Studio C++ Desktop Build Tools, or heavy speech/AI model downloads. None of them are required to operate or extend this project.

### Verify Your Existing Tools in PowerShell

Open Windows PowerShell and run:

```powershell
Set-Location voice_robot_arm

# 1. Verify the backend Python virtual environment (do not rely on bare "python", which may point to Inkscape)
.\backend\.venv\Scripts\python.exe --version

# 2. Verify Flutter (uses your existing <FLUTTER_SDK> installation without modifying it)
flutter --version --suppress-analytics

# 3. Verify Android SDK platform-tools (adb) and check if a phone is plugged in
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" devices -l
```

What you should see:
- Python prints `Python 3.11.17`.
- Flutter prints `Flutter 3.47.9 • channel stable`.
- `adb devices -l` lists your phone with `device` beside its serial when USB debugging is enabled and authorized.

---

## 2.2 Configure the Laptop (Safe First-Time `.env` Setup)

Settings are loaded by `backend/app/config.py` (`Settings`) from `.env`.

1. Open PowerShell in the workspace root:
   ```powershell
   Set-Location voice_robot_arm
   ```
2. Check whether `.env` already exists (do **not** overwrite an existing `.env`):
   ```powershell
   Test-Path .\.env
   ```
   If it prints `False`, copy the template file safely:
   ```powershell
   if (-not (Test-Path .\.env)) { Copy-Item .\.env.example .\.env }
   ```
3. Open `.env` in Notepad (`notepad .\.env`) and verify every value matches simulation-only safety:
   ```ini
   APP_NAME=VoiceRobotArm Backend
   APP_VERSION=0.1.0
   ENVIRONMENT=development

   HOST=127.0.0.1
   PORT=8000

   API_AUTH_TOKEN=PASTE_YOUR_PRIVATE_TOKEN_HERE

   ROBOT_ADAPTER_MODE=simulator
   ENABLE_HARDWARE_MODE=false
   ```
4. Confirm:
   - `ROBOT_ADAPTER_MODE` is `simulator`.
   - `ENABLE_HARDWARE_MODE` is `false`.
   - `API_AUTH_TOKEN` is replaced with your own generated random token (Section 2.3), never left as `replace-with-a-strong-random-token` or blank.

---

## 2.3 API Token — Complete Explanation & Setup

### What the API Token Is and Why You Need It

Even in simulation, the backend protects all control, interpretation, validation, simulator fault, and WebSocket routes with **Bearer Authentication**. Think of `API_AUTH_TOKEN` as a private key shared **only** between your laptop backend and your Android phone so nobody else on the same Wi-Fi network can move the arm or read status without permission.

### How Authentication Works in the Actual Code

1. On the laptop, `backend/app/config.py` reads `API_AUTH_TOKEN` into a Pydantic `SecretStr` field (`api_auth_token`).
2. `backend/app/api/dependencies.py` (`require_api_auth`) and `backend/app/api/routes/ws.py` (`simulator_state_stream`) check every protected HTTP request (`Authorization: Bearer <token>`) and WebSocket handshake using constant-time comparison (`hmac.compare_digest`).
3. **Fail-closed safety:** If `API_AUTH_TOKEN` is empty or missing in `.env`, the backend refuses protected REST requests with `503 AUTH_NOT_CONFIGURED` and closes `/ws/simulator` with WebSocket close code `1008` (`AUTH_NOT_CONFIGURED`). Only `GET /health`, `GET /visualizer`, `GET /app`, and `/static/*` load static HTML/JS without a token—and `/visualizer` / `/app` still require a valid Bearer token before WebSocket or command routes succeed.
4. On the phone, `flutter_app/lib/src/features/voice_control/data/settings_repository.dart` (`SecureSettingsRepository`) saves your URL and token inside Android encrypted storage (`FlutterSecureStorage`, keys `backend_base_url` and `backend_api_token`).
5. **Log protection:** `backend/app/logging_config.py` (`SensitiveDataFilter`) redacts Bearer tokens so they do not leak into backend logs.

### Generate Your Token Safely (Windows PowerShell)

Use your project's Python virtual environment (`secrets.token_urlsafe(32)`) so Windows PowerShell does not accidentally run an unrelated Python installation:

```powershell
.\backend\.venv\Scripts\python.exe -c "import secrets; print(secrets.token_urlsafe(32))"
```

- Copy the printed line into `.env` as `API_AUTH_TOKEN=...` (no quotes or spaces around `=`).
- Do **not** generate a new token every time you start the backend; keep one steady private token in `.env` so your phone stays paired.
- Do **not** put the token in Dart/Python source code, screenshots, or GitHub (`/.env` is already excluded in `.gitignore`).

### How to Replace or Recover From an Invalid Token

- **Symptom:** The app shows **"Token Required"** / **"Backend authentication failed. Check your API Token in Settings."** (`401 INVALID_AUTH_TOKEN` or `503 AUTH_NOT_CONFIGURED`).
- **Fix:**
  1. Check `.env` on your laptop to see what `API_AUTH_TOKEN` is currently set to (or generate a fresh one and restart `uvicorn`).
  2. Open the Android app, tap the top-bar **Settings** sliders icon (`إعدادات` / `tune`), paste the exact matching token into **API Bearer Token**, and tap **Test Connection** then **Save & Connect**. That overwrites the old token inside `FlutterSecureStorage`.

---

## 2.4 Start and Stop the Laptop Backend & Simulator

You do **not** run a separate simulator program. Starting FastAPI (`app.main:app`) automatically constructs `LightweightRobotSimulator` inside `SimulatorRobotAdapter`.

### Start Sequence

1. Open PowerShell and go to `backend/`:
   ```powershell
   Set-Location voice_robot_arm\backend
   ```
2. Choose how your phone will connect:
   - **Option 1 — Laptop Browser Only or Phone over USB (`adb reverse`):**
     ```powershell
     .\.venv\Scripts\python.exe -m uvicorn app.main:app --host 127.0.0.1 --port 8000
     ```
   - **Option 2 — Phone over Local Private Wi-Fi LAN:**
     ```powershell
     .\.venv\Scripts\python.exe -m uvicorn app.main:app --host 0.0.0.0 --port 8000
     ```
3. **What you should see in PowerShell:**
   ```text
   INFO | voice_robot_arm | Starting VoiceRobotArm Backend (adapter=lightweight_python_simulator, mode=SIMULATION)
   INFO:     Application startup complete.
   INFO:     Uvicorn running on http://127.0.0.1:8000 (Press CTRL+C to quit)
   ```
4. **Verify in a second PowerShell window or browser:**
   - Open `http://127.0.0.1:8000/health` → you should see `"status":"ok"`, `"execution_mode":"SIMULATION"`, `"is_simulated":true`, `"auth_configured":true`.
   - Open `http://127.0.0.1:8000/visualizer` → you should see the dark-slate 3D scene showing the 5-DOF geometric arm, `SIMULATION MODE` badge, and the bottom-left **API Bearer Token** + **Connect** box.
   - Open `http://127.0.0.1:8000/docs` → interactive FastAPI Swagger documentation lists all routes.

### Stop Safely

Go to the PowerShell window running `uvicorn` and press `Ctrl + C` once. You should see `Shutting down VoiceRobotArm Backend`. Never close only the phone app thinking it stops the server—stop `uvicorn` in PowerShell when finished.

---

## 2.5 Find Your Laptop IP & Configure Local Wi-Fi / USB

### Why `127.0.0.1` Does Not Work Directly Over Wi-Fi

On your phone, `127.0.0.1` means **the phone itself**, not your laptop! Unless you forward port `8000` over a USB cable (`adb reverse`), the phone must connect to your laptop's Wi-Fi IPv4 address.

### Check Laptop & Phone Wi-Fi

1. In PowerShell on your laptop, run:
   ```powershell
   ipconfig
   ```
2. Find **Wireless LAN adapter Wi-Fi** → **IPv4 Address** (for example, `192.168.x.x`). Ignore `vEthernet`, VirtualBox, or Bluetooth adapters.
3. Confirm your phone is connected to the exact same Wi-Fi router/SSID (your router normally assigns matching subnet numbers like `192.168.1.x`).

### Configure Windows Firewall Safely (Private Network Only)

Windows often classifies a Wi-Fi connection as **Public**, which blocks incoming connections on port `8000`. Check with:

```powershell
Get-NetConnectionProfile | Select-Object InterfaceAlias, NetworkCategory
```

1. Switch your home/lab Wi-Fi profile to **Private** (Windows Settings → Network & Internet → Wi-Fi → Network profile type → **Private**).
2. In an **Administrator PowerShell**, add a rule allowing port `8000` on **Private** networks only:
   ```powershell
   New-NetFirewallRule -DisplayName "VoiceRobotArm Backend 8000" -Direction Inbound -LocalPort 8000 -Protocol TCP -Action Allow -Profile Private
   ```
3. Never create router port-forwarding rules or expose port `8000` on `Public` networks.
4. Quick test before opening the Flutter app: on your phone's mobile browser, open `http://<YOUR_LAPTOP_WIFI_IP>:8000/health`. If JSON loads, Wi-Fi reachability is working!

### Alternative Zero-Firewall Method: USB `adb reverse`

If you have a USB cable plugged in (with USB debugging enabled), run:

```powershell
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" reverse tcp:8000 tcp:8000
```

Then in the Android app's Settings, enter `127.0.0.1` as **Laptop IP / Host** and port `8000`.

---

## 2.6 Install and Connect the Android App

Built APK location:
`flutter_app\build\app\outputs\flutter-apk\app-debug.apk`

### Method A — Install With ADB (Recommended)

1. Connect your Android phone via USB and accept the **Allow USB debugging** prompt.
2. On Xiaomi/MIUI/HyperOS phones, ensure **Developer options → Install via USB** is turned on, keep the screen unlocked, and tap **Install / Allow** on the 10-second confirmation popup when it appears.
3. Run:
   ```powershell
   & "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" install -r "flutter_app\build\app\outputs\flutter-apk\app-debug.apk"
   ```
   You should see `Performing Streamed Install` followed by `Success`.

### Method B — Copy and Install Manually

1. Copy `app-debug.apk` onto your phone's `Download` folder over USB MTP.
2. Tap it in your phone's File Manager and allow installation from unknown/local sources for your file manager.

### Connect the App to Your Laptop

1. Open **VoiceRobotArm** on your phone.
2. Tap the **Settings sliders icon** (`إعدادات الاتصال باللاب توب` / `Laptop Connection Setup`) in the top bar (or the **Settings** button inside the status card).
3. Enter:
   - **Laptop IP / Host:** Your Wi-Fi IPv4 address (or `127.0.0.1` if using `adb reverse`)
   - **Backend Port:** `8000`
   - **API Bearer Token:** The exact `API_AUTH_TOKEN` from your `.env`
4. Tap **Test Connection** and read the message shown below the token field:
   - `Connected (SIMULATION, IDLE)` → Laptop server, authentication, and simulator are all working!
   - `Backend reachable (SIMULATION), enter API Token.` → Server is reachable, but token box is empty.
   - `Backend server is unreachable...` → Wrong IP, `uvicorn` not started with `--host 0.0.0.0`, or Windows Firewall blocking port `8000`.
   - `Backend authentication failed...` → Token does not match `.env`.
5. Tap **Save & Connect**.

### What Each Screen Does

- **Voice Control (`التحكم الصوتي`):** Shows the amber simulation banner, server/simulator status cards, **العربية / EN** language toggle, offline recognition switch, circular microphone button, live transcript box, manual text fallback field, **Command Pipeline & Confirmation** card, and recent command history.
- **3D Simulation (`المحاكاة 3D`):** Shows backend & live WebSocket stream chips (`Connected` / `Reconnecting...` / `Disconnected`), embeds the live Three.js 3D robot canvas (`WebViewWidget`), provides **Reset Camera** and **Reload 3D**, lets you tap a quick mic / confirm bar without leaving 3D view, and shows live `joint_1`–`joint_5` angle chips in degrees and radians.
- **Bottom Persistent Bar (`EMERGENCY STOP` / `إيقاف طارئ (STOP)`):** Always visible across both tabs; calls `POST /stop` and latches software E-Stop until you tap **Reset Simulator E-Stop**.

---

## 2.7 Self-Guided Complete Simulation Tutorial (6 Valid Test Cases)

### Setup Before Test 1

1. Start `uvicorn` in PowerShell (Section 2.4).
2. On your laptop browser, open `http://127.0.0.1:8000/visualizer`, paste your `API_AUTH_TOKEN` into the bottom-left box, and click **Connect**. You should see `State: IDLE | Gripper: OPEN`.
3. Connect the Android app (`Save & Connect`), open the **3D Simulation** tab first to confirm the arm appears, then return to **Voice Control** (or use the laptop browser side-by-side!).

> **Verify it is Simulation, Not Real Hardware:** Both the phone's amber banner (`SIMULATION MODE ACTIVE — Software simulator only (no real hardware)`) and the 3D HUD badge (`SIMULATION MODE • 5-DOF URDF Kinematic Model (Provisional Geometry)`) must remain visible at all times.

### Case 1 — Open Gripper (Egyptian Arabic)

1. **Input:** Switch language to **العربية**, say or type `افتح الماسك`, and tap **تفسير وتحقق**.
2. **App displays:** Stage 1 (`كلام مُلتقط`) and Stage 2 (`OPEN_GRIPPER`), Stage 3 validated (`backend_validated`), lifecycle chip `AWAITING_CONFIRMATION`. Nothing moves yet.
3. **Confirm:** Tap **تأكيد وإرسال للتنفيذ** (`Confirm & Execute`).
4. **Backend returns:** `OPEN_GRIPPER -> COMPLETED (SIMULATION)`, message `"Simulated gripper opened."`.
5. **3D Visualizer:** `Gripper: OPEN`, `joint_4` moves to `-1.05 rad (-60.2°)` and `joint_5` mimics `+1.05 rad (+60.2°)`.
6. **Pass check:** Execution box turns green and `joint_4` / `joint_5` match on both phone and laptop browser.

### Case 2 — Rotate Base Left (English)

1. **Input:** Switch language to **EN** (or keep Arabic—the backend/local phrase tables check both, though matching the UI language switch keeps error messages consistent), say or type `move left`, and tap **Interpret & Validate**.
2. **App displays:** `MOVE_LEFT` + `AWAITING_CONFIRMATION`.
3. **Confirm:** Tap **Confirm & Execute**.
4. **Backend returns:** `MOVE_LEFT -> COMPLETED (SIMULATION)`, message `"Simulated arm rotated left (joint_1)."`.
5. **3D Visualizer:** The base plate and whole upper arm rotate smoothly left around the vertical `Z` axis.
6. **Pass check:** `joint_1 [Z]` chip reads `20.1° (0.35 rad)` on both screens.

### Case 3 — Raise Upper Arm (`MOVE_UP`, Arabic)

1. **Input:** Switch to **العربية**, say or type `ارفع الذراع`, tap **تفسير وتحقق**.
2. **App displays:** `MOVE_UP` + `AWAITING_CONFIRMATION`.
3. **Confirm:** Tap **تأكيد وإرسال للتنفيذ**.
4. **Backend returns:** `MOVE_UP -> COMPLETED (SIMULATION)`, `"Simulated arm moved up (joint_3)."`.
5. **3D Visualizer:** The upper arm (`horizontal_arm`) pitches around `joint_3` (`X` axis).
6. **Pass check:** `joint_3 [X]` updates to `14.3° (0.25 rad)`.

### Case 4 — Close Gripper (`CLOSE_GRIPPER`, English)

1. **Input:** Switch to **EN**, say or type `close gripper`, tap **Interpret & Validate**.
2. **App displays:** `CLOSE_GRIPPER` + `AWAITING_CONFIRMATION`.
3. **Confirm:** Tap **Confirm & Execute**.
4. **Backend returns:** `CLOSE_GRIPPER -> COMPLETED (SIMULATION)`, `"Simulated gripper closed."`.
5. **3D Visualizer:** `Gripper: CLOSED`; both `gripper_right` (`joint_4`) and `gripper_left` (`joint_5`) close together.
6. **Pass check:** `joint_4` and `joint_5` both read `0.0° (0.00 rad)`.

### Case 5 — Return to Home Position (`HOME`, English)

1. **Input:** Say or type `return home`, tap **Interpret & Validate**.
2. **App displays:** `HOME` + `AWAITING_CONFIRMATION`.
3. **Confirm:** Tap **Confirm & Execute**.
4. **Backend returns:** `HOME -> COMPLETED (SIMULATION)`, `"Simulated arm returned to home joint positions (joint_1..3 = 0 rad)."`.
5. **3D Visualizer:** `joint_1`, `joint_2`, and `joint_3` smoothly return to upright home (`0.00 rad`). *(Note: `HOME` resets arm joints `joint_1..3` while preserving gripper open/close state; `/simulator/reset` resets everything including gripper `OPEN`.)*
6. **Pass check:** `joint_1`, `joint_2`, and `joint_3` chips all show `0.0° (0.00 rad)`.

### Case 6 — Emergency Stop & Reset (`POST /stop` + `/robot/estop/reset` vs. `/simulator/reset`)

1. **Trigger:** Tap the big red **EMERGENCY STOP** button at the bottom of any screen.
2. **App displays:** Software E-Stop message (`Simulated emergency stop engaged...`); **Reset Simulator E-Stop** button appears right below it.
3. **3D Visualizer:** HUD badge turns red: `SIMULATION E-STOP ACTIVE (Software Latch)`, `State: STOPPED`.
4. **Reset E-Stop Latch:** Tap **Reset Simulator E-Stop** (which calls `POST /robot/estop/reset`) to release the E-Stop latch while preserving your current joint angles—or tap **Reset Simulator** on the **3D Simulation** tab (`POST /simulator/reset`) to zero all joints and reset gripper/faults back to clean home state.
5. **Pass check:** HUD badge returns to amber `SIMULATION MODE`, `State: IDLE`, and new commands work again.

### Bonus Safety Test — Wi-Fi Disconnect & Reconnect

1. Turn Wi-Fi off on your phone while connected to the **3D Simulation** tab.
2. Within seconds, the **Sim Stream** chip changes from `Connected` to `Reconnecting...` / `Disconnected` (never silently continuing).
3. Turn Wi-Fi back on (or tap **Reconnect**). `IoSimulatorWebSocketClient` reconnects automatically to `/ws/simulator` and syncs the latest `state_snapshot`.
