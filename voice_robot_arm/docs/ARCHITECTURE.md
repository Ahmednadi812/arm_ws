# System Architecture

> **Execution Mode Policy:** Simulation mode (`simulator/`) is the default and only active execution mode. Real hardware integration is **disabled** (`ENABLE_HARDWARE_MODE=false`) until verified specifications and hardware bridges are provided by Ahmed.

---

## 1. End-to-End Architecture

```text
Flutter Android App (Voice Control + Embedded 3D Simulation Screen)
  ├── SpeechRecognitionService (speech_to_text + permission_handler)
  ├── VoiceCommandInterpreter (allowlist preview)
  ├── RobotApiClient (REST + Bearer Auth + Idempotency UUID)
  ├── SimulatorWebSocketClient (IOWebSocketChannel -> /ws/simulator)
  └── Embedded WebViewWidget (hosts laptop Three.js /visualizer?embedded=1)
          │
          │  Local Wi-Fi LAN (HTTP + WebSocket, Bearer Token Protected)
          ▼
FastAPI Backend (backend/)
  ├── Bearer Auth (constant-time hmac.compare_digest)
  ├── BilingualCommandInterpreter (/command/interpret, non-executing)
  ├── CommandAllowlistValidator (/command/validate & /command)
  ├── WebSocket Broadcaster (/ws/simulator) & Static Three.js Host (/visualizer)
  └── RobotAdapter Interface (backend/app/adapters/base.py)
        ├── SimulatorRobotAdapter -> 5-DOF LightweightRobotSimulator (simulator/)
        └── ExternalRobotStubAdapter -> Future Verified ROS 2 / Hardware Bridge
```

---

## 2. Command Lifecycle & Safety Pipeline

Every voice or typed input strictly follows:

`IDLE → LISTENING → TRANSCRIBING → INTERPRETING → VALIDATING → AWAITING_CONFIRMATION → EXECUTING → COMPLETED / FAILED`

1. **Recognized speech != valid command:** Live partial transcripts never trigger validation or robot movement.
2. **Validation != execution:** `POST /command/interpret` and `POST /command/validate` inspect commands via `CommandAllowlistValidator` without mutating simulator state.
3. **Explicit confirmation & duplicate protection:** `POST /command` is invoked only after the user taps **Confirm & Execute**, guarded by an in-flight lock and a per-command UUID `request_id`.
4. **Connection loss safety:** If Wi-Fi/backend drops during execution, the app transitions to `CONNECTION_LOST` and requires status refresh rather than falsely claiming `COMPLETED` or auto-resubmitting motion.

---

## 3. Verified URDF Alignment (`Ahmednadi812/arm_ws`) vs. Visual Placeholder

Inspecting `https://github.com/Ahmednadi812/arm_ws/src/arm_description/urdf/arm.urdf.xacro` confirmed:
- **5 Revolute Joints:**
  - `joint_1` (`base_link` → `base_plate`), origin `(0, 0, 0.307)`, axis `Z`, range `[-π/2, +π/2]`
  - `joint_2` (`base_plate` → `forward_drive_arm`), origin `(-0.02, 0, 0.35)`, axis `X`, range `[-π/2, +π/2]`
  - `joint_3` (`forward_drive_arm` → `horizontal_arm`), origin `(0, 0, 0.8)`, axis `X`, range `[-π/2, +π/2]`
  - `joint_4` (`claw_support` → `gripper_right`), origin `(-0.04, 0.13, -0.1)`, axis `Z`, range `[-π/2, 0.0]`
  - `joint_5` (`claw_support` → `gripper_left`), origin `(-0.22, 0.13, -0.1)`, axis `Z`, range `[0.0, +π/2]`, `mimic` of `joint_4` (`multiplier = -1`)
- **Visual Geometry Note:** Three.js (`backend/app/static/sim_viewer/index.html`) uses those exact URDF origins, axes, and limits with lightweight geometric placeholder links rather than downloading the 14 binary STL files from `arm_ws` (which lack a repository `LICENSE` file).

---

## 4. Real-Time Visualization Synchronization

1. FastAPI bundles `three.min.js` (`r128`, ~589 KB) and `OrbitControls.js` (~26 KB) locally in `backend/app/static/sim_viewer/` so Android WebView works over local Wi-Fi without internet CDN dependencies.
2. Flutter connects to `ws://<laptop-ip>:<port>/ws/simulator` using `IOWebSocketChannel` with an `Authorization: Bearer <token>` header.
3. On initial connect and on every simulator state transition (`EXECUTING`, `COMPLETED`, `FAILED`, `STOPPED`, fault/reset), `LightweightRobotSimulator` broadcasts a `state_snapshot` to all WebSocket subscribers.
4. Flutter updates its native `joint_states` / status UI and forwards the verified snapshot JSON into the embedded Three.js canvas via `WebViewController.runJavaScript("window.updateRobotState(...)")`.
5. The Three.js canvas is strictly read-only; it never sends movement commands back to the backend.

---

## 5. Network & Security Assumptions

- **Trusted Local Wi-Fi LAN:** Intended for phone + laptop on the same private Wi-Fi network; never expose FastAPI without HTTPS/TLS outside a trusted LAN.
- **No Unauthenticated Control:** REST control routes and `/ws/simulator` require `API_AUTH_TOKEN` (fail-closed if empty).
- **Android Transport:** Debug APKs permit LAN HTTP (`src/debug/res/xml/network_security_config.xml`) for local development; release builds forbid cleartext except `127.0.0.1`, `localhost`, and `10.0.2.2`.
- **Android Speech Recognition:** Uses `speech_to_text` (`7.5.0`) + `permission_handler` (`12.0.3`); `ar_EG` offline availability varies by handset and Google Speech Services packs; no external audio upload or paid APIs are used.
