# VoiceRobotArm — Android Voice Control, FastAPI Gateway & 3D Simulator

> **Scope & Safety Policy:** This `voice_robot_arm/` directory contains **Bassam's standalone Flutter Android voice-control application, FastAPI gateway, deterministic bilingual NLU, lightweight 5-DOF software simulator, and embedded Three.js 3D visualizer**. It sits independently alongside Ahmed's ROS 2 workspace (`src/`) without modifying any existing ROS 2 packages.  
> **Simulation Only Notice:** The active simulator is a **pure-Python software state simulator and visual placeholder**. It is **not** a physical robot controller, Gazebo physics simulation, or hardware driver (`ROBOT_ADAPTER_MODE=simulator`, `ENABLE_HARDWARE_MODE=false`).

---

## 0. Complete Documentation Index (For Ahmed & Bassam)

### For Ahmed (ROS 2, MoveIt 2, `ros2_control` & Hardware Integration)
| Guide | Purpose |
|---|---|
| **[FRIEND_ROS2_HARDWARE_HANDOFF.md](docs/FRIEND_ROS2_HARDWARE_HANDOFF.md)** | Full ROS 2 & hardware specification for Ahmed: verified `arm_ws` URDF/controller audit, delivered `armInterface` / Arduino / `ros2_voice_bridge.py` / `LICENSE` inventory, remaining Gazebo/hardware bench verification checklist, `BRIDGE_API.md` alignment, and 9-stage hardware plan. |
| **[INTEGRATION_REQUIREMENTS.md](docs/INTEGRATION_REQUIREMENTS.md)** | Concise technical checklist of ROS 2 / MoveIt 2 / Arduino contracts required before activating hardware mode. |
| **[BRIDGE_API.md](docs/BRIDGE_API.md)** | Authenticated HTTP/JSON bridge contract implemented by `ExternalRobotAdapter` (`POST /command`, `/stop`, `/estop/reset`, `/status`). |
| **[TEAM_WORKFLOW.md](docs/TEAM_WORKFLOW.md)** | Package ownership boundaries, contract versioning, and the **Return Checklist** Ahmed fills out when his ROS 2 hardware side is ready. |
| **[API_SPECIFICATION.md](docs/API_SPECIFICATION.md)** | Complete REST, WebSocket (`/ws/simulator`), error code, and idempotency specification exposed by FastAPI. |
| **[CONNECTING_REAL_ROBOT.md](docs/CONNECTING_REAL_ROBOT.md)** | Step-by-step architecture & safety rules for later connecting Ahmed's ROS 2 robot bridge cleanly behind `ENABLE_HARDWARE_MODE`. |

### System Overview, Daily Usage & Extension Guides (For Bassam)
| Guide | Purpose |
|---|---|
| **[PROJECT_OVERVIEW_FOR_OWNER.md](docs/PROJECT_OVERVIEW_FOR_OWNER.md)** | Plain-English explanation of Flutter, FastAPI, Python simulator, Three.js visualizer, WebSocket, Bearer token, ROS 2, MoveIt 2, `ros2_control`, and Arduino. |
| **[ARCHITECTURE.md](docs/ARCHITECTURE.md)** | End-to-end architecture diagrams, lifecycle states, URDF joint specs, and security assumptions. |
| **[USER_START_HERE.md](docs/USER_START_HERE.md)** | First-time laptop & phone setup, `.env` / `API_AUTH_TOKEN` setup, Wi-Fi/USB connection, and 6 hands-on simulation test cases. |
| **[COMMAND_REFERENCE.md](docs/COMMAND_REFERENCE.md)** | Complete table of all `14` provisional commands and supported English, Arabic, and Egyptian Arabic (`ar_EG`) phrases. |
| **[ADDING_NEW_COMMANDS.md](docs/ADDING_NEW_COMMANDS.md)** | Step-by-step tutorial showing how to safely add new voice phrases or new allowlisted simulator commands. |
| **[TESTING_AND_TROUBLESHOOTING_FOR_OWNER.md](docs/TESTING_AND_TROUBLESHOOTING_FOR_OWNER.md)** | PowerShell verification commands, ADB/backend log checks, and troubleshooting table. |
| **[ANDROID_BUILD_AND_RELEASE.md](docs/ANDROID_BUILD_AND_RELEASE.md)** | Debug APK build/update steps and Debug vs. Release HTTP security configuration. |
| **[TEST_REPORT.md](docs/TEST_REPORT.md)** & **[TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md)** | Verified automated test coverage and quick fixes. |

---

## 1. Repository Layout

```text
voice_robot_arm/
├── flutter_app/          # Android-only Flutter app (Voice Control + embedded 3D WebView)
├── backend/              # FastAPI REST + WebSocket backend, Bearer auth, EN/AR NLU, allowlist
├── simulator/            # Pure-Python 5-DOF kinematic simulator & WebSocket state publisher
├── docs/                 # Setup, owner manuals, command reference & ROS 2 hardware handoff specs
├── tests/                # Automated backend, NLU, bridge, simulator & WebSocket pytest suite (57 tests)
├── scripts/              # PowerShell helper scripts for Windows setup, checks & USB ADB install
├── pytest.ini            # Pytest configuration scoped to tests/ and backend/
├── .env.example          # Environment variable template (placeholders only; never commit .env)
└── .gitignore            # Excludes .env, .venv, caches, Android local files & build artifacts
```

---

## 2. How the Flutter App & FastAPI Backend Communicate

```text
Android App (flutter_app/)
  ├── Voice Capture (speech_to_text: ar_EG / en_US + manual text fallback)
  ├── Confirmation Gate (IDLE -> INTERPRETING -> VALIDATING -> AWAITING_CONFIRMATION -> EXECUTING)
  ├── Embedded 3D Simulation Screen (WebViewWidget -> /visualizer?embedded=1)
  │
  │  HTTP + WebSocket (Bearer API_AUTH_TOKEN, UUID request_id idempotency)
  ▼
FastAPI Backend (backend/)
  ├── Bearer Auth (constant-time hmac.compare_digest; fail-closed if token empty)
  ├── Deterministic Bilingual NLU (/command/interpret, non-executing)
  ├── Strict Allowlist Validator (/command/validate & /command)
  ├── Live State Stream (/ws/simulator), Static Three.js Viewer (/visualizer) & Web Control Center (/app)
  └── RobotAdapter Contract
        ├── [ACTIVE] SimulatorRobotAdapter -> simulator/ (5-DOF joint_1..joint_5)
        ├── [STUBBED] ExternalRobotStubAdapter -> 503 HARDWARE_ADAPTER_NOT_CONFIGURED (fails closed)
        └── [GATED] ExternalRobotAdapter -> docs/BRIDGE_API.md (requires ROBOT_ADAPTER_MODE=external + ENABLE_HARDWARE_MODE=true + URL + token)
```

- **Authentication:** All command, status, interpret, validate, stop, simulator control, and WebSocket endpoints require `Authorization: Bearer <API_AUTH_TOKEN>` (except public liveness `GET /health` and static viewer assets).
- **Non-Executing Interpret & Validate:** Live partial speech transcripts never trigger robot commands. `POST /command/interpret` and `POST /command/validate` inspect transcripts/commands without mutating simulator state. Motion executes only on `POST /command` after explicit confirmation on the phone.
- **Duplicate Execution Protection:** Client sends a per-command UUID `request_id` guarded against double-taps and network retries.

---

## 3. Configure Environment & API Token (No Hardcoded Secrets)

1. From `voice_robot_arm/`, copy `.env.example` to `.env` (never commit `.env`):
   ```powershell
   Copy-Item .\.env.example .\.env
   ```
2. Create a Python 3.11 virtual environment inside `backend/` and install packages from `backend/requirements.txt`:
   ```powershell
   python -m venv backend\.venv
   .\backend\.venv\Scripts\python.exe -m pip install -r backend\requirements.txt
   ```
3. Generate a private `API_AUTH_TOKEN`:
   ```powershell
   .\backend\.venv\Scripts\python.exe -c "import secrets; print(secrets.token_urlsafe(32))"
   ```
4. Set `.env` using your generated token while keeping hardware mode disabled:
   ```ini
   API_AUTH_TOKEN=PASTE_YOUR_PRIVATE_TOKEN_HERE
   ROBOT_ADAPTER_MODE=simulator
   ENABLE_HARDWARE_MODE=false
   ```

---

## 4. Run the Backend, Simulator & 3D Visualizer

Start FastAPI (which initializes `LightweightRobotSimulator` automatically inside `SimulatorRobotAdapter`):

- **Localhost / USB (`adb reverse tcp:8000 tcp:8000`):**
  ```powershell
  Set-Location backend
  .\.venv\Scripts\python.exe -m uvicorn app.main:app --host 127.0.0.1 --port 8000
  ```
- **Private Wi-Fi LAN (Android phone on same trusted Wi-Fi network):**
  ```powershell
  Set-Location backend
  .\.venv\Scripts\python.exe -m uvicorn app.main:app --host 0.0.0.0 --port 8000
  ```
- Or use the helper scripts from `voice_robot_arm/`:
  - `.\scripts\check_environment.ps1`
  - `.\scripts\start_backend.ps1` (pass `-Lan` for Private Wi-Fi)
  - `.\scripts\check_connection.ps1`
  - `.\scripts\install_android.ps1 -ReversePort`

### Connect the Android App
1. Build and install `flutter_app/build/app/outputs/flutter-apk/app-debug.apk`.
2. Open **Settings** in the app and enter:
   - **Laptop IP / Host:** `127.0.0.1` (with `adb reverse`) or your laptop Wi-Fi IPv4 address (`192.168.x.x`)
   - **Backend Port:** `8000`
   - **API Bearer Token:** exact token from `.env`
3. Tap **Test Connection**, then **Save & Connect**.

### How the 3D Visualizer Works
- FastAPI serves locally bundled `three.min.js` and `OrbitControls.js` (`backend/app/static/sim_viewer/`) so Android `WebViewWidget` works over local Wi-Fi without CDN internet access.
- Both `/visualizer` (standalone browser), `/app` (Web Control & Voice Center with embedded `<iframe>`), and `/visualizer?embedded=1` (embedded inside Android's **3D Simulation** tab) render read-only geometric placeholder links positioned at the verified 5-DOF origins, axes, and limits (`joint_1`–`joint_5`, with `joint_5 = -joint_4` mimic) from `arm.urdf.xacro`—updating smoothly via authenticated `WS /ws/simulator` `state_snapshot` broadcasts.

---

## 5. Current Supported Commands (Provisional Simulation Catalog)

All commands are strictly allowlisted (no arbitrary joint angles, digits, speeds, or external hardware parameters are accepted):

| Command ID | Purpose in Simulator | Example English | Example Arabic (`ar_EG` / MSA) |
|---|---|---|---|
| `MOVE_LEFT` | Rotate base `joint_1` `+0.35 rad` (clamped `±π/2`) | `move left`, `turn left` | `حرك لليسار`, `لف شمال` |
| `MOVE_RIGHT` | Rotate base `joint_1` `-0.35 rad` | `move right`, `turn right` | `حرك لليمين`, `لف يمين` |
| `MOVE_UP` | Pitch upper arm `joint_3` `+0.25 rad` | `move up`, `raise arm` | `ارفع الذراع`, `اطلع لفوق` |
| `MOVE_DOWN` | Pitch upper arm `joint_3` `-0.25 rad` | `move down`, `lower arm` | `نزل الذراع`, `انزل لتحت` |
| `MOVE_FORWARD` | Pitch shoulder `joint_2` `-0.25 rad` | `move forward`, `go forward` | `حرك للامام`, `اطلع لقدام` |
| `MOVE_BACKWARD` | Pitch shoulder `joint_2` `+0.25 rad` | `move backward`, `go back` | `حرك للخلف`, `ارجع لورا` |
| `OPEN_GRIPPER` | Open gripper (`joint_4 = -1.05`, `joint_5 = +1.05`) | `open gripper`, `release` | `افتح الماسك`, `سيب` |
| `CLOSE_GRIPPER` | Close gripper (`joint_4 = 0.0`, `joint_5 = 0.0`) | `close gripper`, `grab` | `اقفل الماسك`, `امسك` |
| `HOME` | Return `joint_1..3` to `0.0 rad` | `home`, `return home` | `نقطة البداية`, `ارجع للبداية` |
| `WAKE_UP` | MoveIt Task 0 ready pose (`0,0,0` + open gripper `-0.7`) | `wake up`, `get ready`, `task 0` | `اصحى`, `استعد`, `تاسك 0` |
| `PICK_OBJECT` | MoveIt Task 1 pick pose (`-1.14,-0.6,-0.07` + close gripper `0`) | `pick pen`, `pick up`, `grab pen`, `task 1` | `امسك القلم`, `التقط القلم`, `تاسك 1` |
| `PLACE_OBJECT` | MoveIt Task 3 place pose (`0.7,-0.45,-0.25` + open gripper `-0.7`) | `place pen`, `put down`, `release pen`, `task 3` | `سيب القلم`, `حط القلم`, `تاسك 3` |
| `SLEEP` | MoveIt Task 2 sleep pose (`-1.57,0,-0.9` + close gripper `0`) | `sleep`, `go to sleep`, `park arm`, `task 2` | `نيم الذراع`, `وضع النوم`, `تاسك 2` |
| `STOP` | Preempt motion & latch software E-Stop | `stop`, `emergency stop` | `توقف`, `ايقاف طارئ`, `قف` |

---

## 6. Running Automated Tests

- **Backend, NLU, Simulator & WebSocket Tests (`pytest`):**
  ```powershell
  Set-Location voice_robot_arm
  .\backend\.venv\Scripts\python.exe -m pytest -v
  ```
- **Flutter Static Analysis & Unit/Widget Tests (`flutter_app/`):**
  ```powershell
  Set-Location voice_robot_arm\flutter_app
  flutter pub get
  flutter analyze --suppress-analytics
  flutter test -r expanded --suppress-analytics
  ```

---

## 7. Simulation vs. ROS 2 Bridge & Hardware Integration

- **Default Windows Simulation Mode (`ROBOT_ADAPTER_MODE=simulator`, `ENABLE_HARDWARE_MODE=false`):** Voice capture, bilingual NLU, allowlist validation, Bearer auth, idempotency, URDF joint-clamping simulation (`14` commands including Tasks `0`–`3`), WebSocket live updates, `/app` Web Control Center, and embedded 3D visualization.
- **Delivered by Ahmed in `arm_ws` (`feat/ros2-hardware-voice-integration`):**
  1. `LICENSE` (MIT License), `src/arm_controller/src/arm_interface.cpp` (`libserial` plugin), and `src/arm_firmware/firmware/robot_control/robot_control.ino` (115200-baud Arduino servo firmware).
  2. `src/arm_msgs/`, `src/arm_remote/` (`task_server.cpp` MoveIt Tasks `0..3`, `angles_converter.cpp`, `alexa_interface.py`, and `ros2_voice_bridge.py` implementing [BRIDGE_API.md](docs/BRIDGE_API.md) on port `8100`), `src/arm_bringup/` (`simulated_robot.launch.py`, `real_robot.launch.py`), and `run_voice_app.sh`.
- **Remaining Ubuntu / Physical Hardware Verification (see [FRIEND_ROS2_HARDWARE_HANDOFF.md](docs/FRIEND_ROS2_HARDWARE_HANDOFF.md) & [INTEGRATION_REQUIREMENTS.md](docs/INTEGRATION_REQUIREMENTS.md)):**
  1. Confirm `arm_moveit/config/moveit_controllers.yaml` (`joint_4`, `joint_5`) vs. `arm_controller/config/arm_controllers.yaml` (`joint_4` only) cleanly executes `TaskServer` goals in live Gazebo / ROS 2 runs.
  2. Verify real servo bench movement under external power with open-loop `ArmInterface::read()` caveat and an independent physical power-cutoff E-Stop switch.
  3. Test live Ubuntu `ros2_voice_bridge.py` <-> FastAPI (`ExternalRobotAdapter`) <-> physical Android phone end-to-end (still simulated-only on Windows here).
