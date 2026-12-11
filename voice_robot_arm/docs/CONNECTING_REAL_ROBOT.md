# Connecting the Real Robot — Future Operator Guide (For Bassam)

> **CRITICAL CURRENT STATUS:** Real physical hardware connection is **DISABLED BY DEFAULT** (`ROBOT_ADAPTER_MODE=simulator`, `ENABLE_HARDWARE_MODE=false`). Requesting `external` mode without `ENABLE_HARDWARE_MODE=true`, `EXTERNAL_ROBOT_BASE_URL`, and `EXTERNAL_ROBOT_TOKEN` intentionally returns `ExternalRobotStubAdapter` (`503 HARDWARE_ADAPTER_NOT_CONFIGURED`). While `ExternalRobotAdapter` (`backend/app/adapters/external_adapter.py`) and [BRIDGE_API.md](BRIDGE_API.md) are ready against mocked bridge tests, **do NOT activate hardware mode until Ahmed completes Stages 1–6 and hosts a verified ROS 2 bridge.**

---

## 1. End-to-End Architecture (Unchanged)

```text
Android App (Voice / Confirm / Embedded 3D)
    │
    │  REST + WebSocket + API_AUTH_TOKEN
    ▼
FastAPI Backend (Authentication + Bilingual NLU + CommandAllowlistValidator + Safety)
    │
    │  RobotAdapter Interface
    ├──► SimulatorRobotAdapter (DEFAULT / SAFE OFFLINE)
    └──► Verified ROS 2 Hardware Adapter (DISABLED UNTIL AUTHORIZED)
              │
              ▼
         ROS 2 Robot Bridge ──► MoveIt 2 + ros2_control ──► Arduino & Motors
```

---

## 2. What Must Be True Before You Touch Anything

1. Ahmed has returned the completed checklist in `docs/TEAM_WORKFLOW.md` and passed Stages 1–6 (`docs/FRIEND_ROS2_HARDWARE_HANDOFF.md`).
2. `ExternalRobotStubAdapter` fails closed whenever required settings are missing; `ExternalRobotAdapter` (`backend/app/adapters/external_adapter.py`) speaks the authenticated HTTP bridge contract documented in [BRIDGE_API.md](BRIDGE_API.md), which must be implemented on Ahmed's ROS 2 host after Stages 1–6 pass.
3. A **physical hardware Emergency Stop switch** is wired directly to the robot power/driver system and tested independently with zero software running.
4. The arm is clamped securely in an unobstructed bench workspace, powered with verified voltage/current limits, and at a known safe starting pose.

---

## 3. Where ROS 2 vs. FastAPI Run

- **Option A — Two Computers (Most Likely):**
  - **Ahmed's Linux/Robot Computer (or Raspberry Pi/Ubuntu Laptop):** Runs ROS 2 (`robot_state_publisher`, `ros2_control` + `armInterface`, MoveIt 2 `move_group`, and the authenticated ROS 2 Bridge), wired by USB serial (`/dev/ttyACM0`) to the Arduino.
  - **Bassam's Windows Laptop:** Runs FastAPI (`uvicorn`), hosts the 3D visualizer, talks to the ROS 2 Bridge over trusted LAN/HTTPS, and serves the Android app.
- **Option B — One Linux Laptop:** Only if both ROS 2 and FastAPI run directly on the Ubuntu machine connected to Arduino (not Bassam's current Windows setup).

FastAPI **always** sits in the middle between the Android phone and ROS 2 so the phone never talks to raw ROS 2 DDS topics directly.

---

## 4. Required Safety Rules for Hardware Mode

When hardware integration is implemented later, all of these invariants stay enforced:
- `ROBOT_ADAPTER_MODE=simulator` and `ENABLE_HARDWARE_MODE=false` remain the safe default in `.env.example` and fresh installs.
- Switching to hardware mode must require **both** `ROBOT_ADAPTER_MODE=external` **and** `ENABLE_HARDWARE_MODE=true` **and** a valid authenticated `EXTERNAL_ROBOT_BASE_URL` **and** `EXTERNAL_ROBOT_TOKEN`. If any piece is missing or invalid, the backend **fails closed** (`503 HARDWARE_ADAPTER_NOT_CONFIGURED`).
- **No silent fallback:** If hardware disconnects, the backend must **never** silently switch to the Python simulator (`is_simulated` stays `false`, status reports disconnected/error).
- **No automatic activation or command replay:** Starting the server or reconnecting Wi-Fi must never re-send a previously queued motion command.
- Every physical move still passes allowlist validation + explicit Android user confirmation before execution.

---

## 5. Future Step-by-Step Real-Robot Connection Procedure

Once Ahmed's ROS 2 system and verified hardware adapter are ready:

1. **Ahmed starts the ROS 2 / Arduino stack** on the Linux host (hardware controllers active, RViz/telemetry verified, Arduino powered safely, hand on physical E-Stop).
2. **Configure Bassam's `.env`** *(future approved config only — do not set today)*:
   - Set `ROBOT_ADAPTER_MODE=external`
   - Set `ENABLE_HARDWARE_MODE=true`
   - Set `EXTERNAL_ROBOT_BASE_URL` and `EXTERNAL_ROBOT_TOKEN` to Ahmed's verified authenticated ROS 2 bridge URL and Bearer token (see [BRIDGE_API.md](BRIDGE_API.md))
   - Keep a strong `API_AUTH_TOKEN`
3. **Start FastAPI** on Bassam's laptop and immediately verify `GET /health` and `GET /robot/status` (using PowerShell before touching the phone!):
   - Confirm `"is_simulated": false`
   - Confirm `"execution_mode"` reports connected real-hardware mode (not `SIMULATION` or `HARDWARE_UNCONFIGURED`)
   - Confirm `"hardware_connected": true`
   - Confirm `"physical_estop_verified": true`
   - Confirm `joint_states` reflects live non-zero/actual readouts from the robot sensors/controllers.
4. **Verify phone telemetry first (Zero motion):**
   - Connect the Android app, confirm the simulation banner is replaced by the real-hardware connected status indicator, open the **3D Simulation** tab, and confirm live joint angles match the physical arm's actual pose before sending any move command.
5. **Authorize the first supervised test command:**
   - Start with the lowest-risk step (e.g., `OPEN_GRIPPER` or a small verified step confirmed safe by Ahmed).
   - Speak or type → inspect interpreted command + backend validation → tap **Confirm & Execute** while Ahmed watches the physical arm with hand near the physical E-Stop.
   - Verify the phone UI and live 3D telemetry match physical arm movement.

---

## 6. How to Disconnect and Return Safely to Simulation Mode

When hardware testing ends:
1. Command the arm to a safe resting/home position or power down actuators cleanly per Ahmed's shutdown procedure.
2. Press `Ctrl + C` in the PowerShell window running `uvicorn`.
3. Edit `.env`:
   - Set `ROBOT_ADAPTER_MODE=simulator`
   - Set `ENABLE_HARDWARE_MODE=false`
4. Restart `uvicorn` and verify `GET /health` returns `"execution_mode": "SIMULATION"` and `"is_simulated": true` before testing offline again.
