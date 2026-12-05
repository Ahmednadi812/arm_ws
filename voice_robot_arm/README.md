# VoiceRobotArm — Android Voice Control, FastAPI Gateway & 3D Simulator

> **Scope & Safety Policy:** This `voice_robot_arm/` directory contains **Bassam's standalone Flutter Android voice-control application, FastAPI gateway, deterministic bilingual NLU, lightweight 5-DOF software simulator, and embedded Three.js 3D visualizer**. It sits independently alongside Ahmed's ROS 2 workspace (`src/`) without modifying any existing ROS 2 packages.  
> **Simulation Only Notice:** The active simulator is a **pure-Python software state simulator and visual placeholder**. It is **not** a physical robot controller, Gazebo physics simulation, or hardware driver (`ROBOT_ADAPTER_MODE=simulator`, `ENABLE_HARDWARE_MODE=false`).

---

## 0. Complete Documentation Index (For Ahmed & Bassam)

### For Ahmed (ROS 2, MoveIt 2, `ros2_control` & Hardware Integration)
| Guide | Purpose |
|---|---|
| **[FRIEND_ROS2_HARDWARE_HANDOFF.md](docs/FRIEND_ROS2_HARDWARE_HANDOFF.md)** | Full ROS 2 & hardware specification for Ahmed: live `arm_ws` URDF/controller audit, `joint_5` mimic mismatch details, missing `armInterface` / Arduino / `LICENSE` findings, A–G preparation checklist, proposed HTTP/WebSocket bridge contract, and 9-stage hardware plan. |
| **[INTEGRATION_REQUIREMENTS.md](docs/INTEGRATION_REQUIREMENTS.md)** | Concise technical checklist of ROS 2 / MoveIt 2 / Arduino contracts required before replacing `ExternalRobotStubAdapter`. |
| **[TEAM_WORKFLOW.md](docs/TEAM_WORKFLOW.md)** | Package ownership boundaries, contract versioning, and the **Return Checklist** Ahmed fills out when his ROS 2 hardware side is ready. |
| **[API_SPECIFICATION.md](docs/API_SPECIFICATION.md)** | Complete REST, WebSocket (`/ws/simulator`), error code, and idempotency specification exposed by FastAPI. |
| **[CONNECTING_REAL_ROBOT.md](docs/CONNECTING_REAL_ROBOT.md)** | Step-by-step architecture & safety rules for later connecting Ahmed's ROS 2 robot bridge cleanly behind `ENABLE_HARDWARE_MODE`. |

### System Overview, Daily Usage & Extension Guides (For Bassam)
| Guide | Purpose |
|---|---|
| **[PROJECT_OVERVIEW_FOR_OWNER.md](docs/PROJECT_OVERVIEW_FOR_OWNER.md)** | Plain-English explanation of Flutter, FastAPI, Python simulator, Three.js visualizer, WebSocket, Bearer token, ROS 2, MoveIt 2, `ros2_control`, and Arduino. |
| **[ARCHITECTURE.md](docs/ARCHITECTURE.md)** | End-to-end architecture diagrams, lifecycle states, URDF joint specs, and security assumptions. |
| **[USER_START_HERE.md](docs/USER_START_HERE.md)** | First-time laptop & phone setup, `.env` / `API_AUTH_TOKEN` setup, Wi-Fi/USB connection, and 6 hands-on simulation test cases. |
| **[COMMAND_REFERENCE.md](docs/COMMAND_REFERENCE.md)** | Complete table of all `10` provisional commands and supported English, Arabic, and Egyptian Arabic (`ar_EG`) phrases. |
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
├── tests/                # Automated backend, NLU, simulator & WebSocket pytest suite (20 tests)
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
  ├── Live State Stream (/ws/simulator) & Static Three.js Viewer (/visualizer)
  └── RobotAdapter Contract
        ├── [ACTIVE] SimulatorRobotAdapter -> simulator/ (5-DOF joint_1..joint_5)
        └── [STUBBED] ExternalRobotStubAdapter -> 503 HARDWARE_ADAPTER_NOT_CONFIGURED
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
- Both `/visualizer` (standalone browser) and `/visualizer?embedded=1` (embedded inside Android's **3D Simulation** tab) render read-only geometric placeholder links positioned at the verified 5-DOF origins, axes, and limits (`joint_1`–`joint_5`, with `joint_5 = -joint_4` mimic) from `arm.urdf.xacro`—updating smoothly via authenticated `WS /ws/simulator` `state_snapshot` broadcasts.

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

## 7. Simulation vs. Future ROS 2 Hardware Integration

- **Currently Simulation Only:** Voice capture, bilingual NLU, allowlist validation, Bearer auth, idempotency, URDF joint-clamping simulation, WebSocket live updates, and embedded 3D visualization.
- **Pending Ahmed's ROS 2 & Hardware Work (see [FRIEND_ROS2_HARDWARE_HANDOFF.md](docs/FRIEND_ROS2_HARDWARE_HANDOFF.md), [INTEGRATION_REQUIREMENTS.md](docs/INTEGRATION_REQUIREMENTS.md) & [TEAM_WORKFLOW.md](docs/TEAM_WORKFLOW.md)):**
  1. Implementing the missing `arm_controller/armInterface` C++ hardware plugin and Arduino firmware.
  2. Resolving the `joint_5` mimic vs. controller configuration mismatches across `arm_controllers.yaml`, `moveit_controllers.yaml`, and `arm.srdf`.
  3. Confirming ROS 2 distribution/launch steps, STL `LICENSE` declaration, MoveIt 2 planning, independent physical E-Stop wiring, and defining the authenticated ROS 2 bridge API that replaces `ExternalRobotStubAdapter`.
