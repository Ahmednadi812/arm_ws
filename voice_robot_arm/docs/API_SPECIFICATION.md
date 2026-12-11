# API Specification (Provisional Phase 3 Contract)

Base URL (local development): `http://127.0.0.1:8000`

> **Note:** The command catalog and payloads below are provisional for Phase 3 simulation and testing. They will be refined once the hardware/ROS 2 team confirms supported robot operations.

---

## 1. Authentication

All endpoints except `GET /health` require Bearer token authentication:

```http
Authorization: Bearer <API_AUTH_TOKEN>
```

- Missing or malformed header → `401 Unauthorized` (`MISSING_AUTH_TOKEN`)
- Wrong token → `401 Unauthorized` (`INVALID_AUTH_TOKEN`)
- Unconfigured server token → `503 Service Unavailable` (`AUTH_NOT_CONFIGURED`)

---

## 2. Endpoints

### `GET /health` (Public Liveness)
Returns backend readiness and active adapter mode without exposing credentials.

```json
{
  "status": "ok",
  "app_name": "VoiceRobotArm Backend",
  "app_version": "0.1.0",
  "execution_mode": "SIMULATION",
  "is_simulated": true,
  "robot_adapter": "lightweight_python_simulator",
  "adapter_connected": true,
  "auth_configured": true,
  "timestamp": "2026-12-05T01:15:00Z"
}
```

### `GET /robot/status` (Authenticated)
Returns current simulated or external robot state.

```json
{
  "execution_mode": "SIMULATION",
  "is_simulated": true,
  "hardware_connected": false,
  "adapter_name": "lightweight_python_simulator",
  "connected": true,
  "motion_state": "IDLE",
  "gripper_state": "OPEN",
  "emergency_stopped": false,
  "physical_estop_verified": false,
  "active_command_id": null,
  "last_command": "MOVE_LEFT",
  "simulated_pose": {
    "x": -0.25,
    "y": 0.0,
    "z": 0.0,
    "note": "Abstract simulated workspace coordinates (not real robot kinematics)"
  },
  "joint_states": [
    {"name": "joint_1", "position_rad": 0.35, "min_rad": -1.5708, "max_rad": 1.5708, "axis": "Z", "mimic_of": null},
    {"name": "joint_2", "position_rad": 0.0, "min_rad": -1.5708, "max_rad": 1.5708, "axis": "X", "mimic_of": null},
    {"name": "joint_3", "position_rad": 0.0, "min_rad": -1.5708, "max_rad": 1.5708, "axis": "X", "mimic_of": null},
    {"name": "joint_4", "position_rad": -1.05, "min_rad": -1.5708, "max_rad": 0.0, "axis": "Z", "mimic_of": null},
    {"name": "joint_5", "position_rad": 1.05, "min_rad": 0.0, "max_rad": 1.5708, "axis": "Z", "mimic_of": "joint_4"}
  ],
  "model_notice": "URDF kinematics verified from Ahmednadi812/arm_ws (5-DOF joint_1..joint_5); visual link meshes are lightweight provisional placeholders.",
  "warnings": [
    "SIMULATION MODE ACTIVE: Responses do not reflect physical robot hardware."
  ],
  "timestamp": "2026-12-05T01:15:05Z"
}
```

### `GET /commands` (Authenticated)
Returns the provisional allowlisted commands (`provisional: true`) and recent execution history (newest first).

### `GET /commands/{command_id}` (Authenticated)
Returns execution status and metadata for a specific `command_id`, or `404 COMMAND_NOT_FOUND`.

### `POST /command/interpret` (Authenticated, Non-Executing)
Interprets a recognized natural-language phrase (`transcript`, `language`) deterministically against the provisional allowlist and validates any matched command with `CommandAllowlistValidator` **without executing** on the simulator.

**Request:**
```json
{
  "transcript": "افتح الماسك",
  "language": "ar"
}
```

**Response (`200 OK`):**
```json
{
  "interpretation_status": "VALID",
  "transcript": "افتح الماسك",
  "normalized_transcript": "افتح الماسك",
  "language": "ar",
  "command": "OPEN_GRIPPER",
  "parameters": {},
  "backend_validated": true,
  "explanation": "تم تفسير 'افتح الماسك' إلى الأمر المؤقت OPEN_GRIPPER.",
  "candidates": [],
  "execution_mode": "SIMULATION",
  "is_simulated": true,
  "timestamp": "2026-12-05T01:55:00Z"
}
```
`interpretation_status` values: `VALID`, `AMBIGUOUS`, `UNSUPPORTED`, `UNRECOGNIZED`.

### `POST /command/validate` (Authenticated, Non-Executing)
Runs `CommandAllowlistValidator` on a `CommandRequest` without dispatching to the robot adapter or simulator. Returns `200 OK` (`valid: true`) when allowlisted, or `422` (`UNKNOWN_COMMAND` / `DISALLOWED_PARAMETERS`) when rejected.

### `POST /command` (Authenticated)
Validates a structured command against the allowlist and dispatches it through `RobotAdapter`.
Accepted `source` values: `"manual"`, `"ui"`, `"voice"`, `"voice_placeholder"`.

**Request:**
```json
{
  "command": "MOVE_LEFT",
  "parameters": {},
  "language": "en",
  "request_id": "optional-client-idempotency-key",
  "source": "manual"
}
```

**Success Response (`200 OK`):**
```json
{
  "command_id": "cmd_a1b2c3d4e5f6",
  "request_id": "optional-client-idempotency-key",
  "command": "MOVE_LEFT",
  "parameters": {},
  "language": "en",
  "source": "manual",
  "status": "COMPLETED",
  "execution_mode": "SIMULATION",
  "is_simulated": true,
  "hardware_connected": false,
  "message": "Simulated arm moved left.",
  "error_code": null,
  "duplicate_replay": false,
  "created_at": "2026-12-05T01:15:05Z",
  "completed_at": "2026-12-05T01:15:05Z"
}
```

### `POST /stop` (Authenticated, High Priority)
Immediately triggers adapter stop, preempts any in-flight simulated command, and latches software E-Stop.

**Request (optional body):**
```json
{
  "reason": "Operator emergency stop",
  "request_id": "optional-stop-id"
}
```

**Response (`200 OK`):**
```json
{
  "status": "STOPPED",
  "execution_mode": "SIMULATION",
  "is_simulated": true,
  "hardware_connected": false,
  "emergency_stopped": true,
  "physical_estop_verified": false,
  "interrupted_command_id": "cmd_a1b2c3d4e5f6",
  "message": "Simulated emergency stop engaged (Operator emergency stop). NOTE: Simulation only; physical hardware E-Stop is not present.",
  "request_id": "...",
  "timestamp": "2026-12-05T01:15:10Z"
}
```

### `POST /robot/estop/reset` (Authenticated)
Clears a latched emergency stop across either `SIMULATION` or `HARDWARE` modes and returns fresh `RobotStatusResponse` telemetry **without resetting joint angles**. On the unconfigured external stub, returns `501 ESTOP_RESET_UNSUPPORTED`.

### `WS /ws/simulator` (Authenticated Real-Time State Stream)
Streams live simulator or hardware-bridge status updates (`type: "state_snapshot"`, `data: RobotStatusResponse`) on connect and whenever state changes, plus 15s `heartbeat` frames and `ping` → `pong` keepalives.
Authentication uses `Authorization: Bearer <API_AUTH_TOKEN>` (or `Sec-WebSocket-Protocol: bearer, <token>` for browser clients). Unauthenticated connections are closed with `1008` policy violation.

### `GET /visualizer`, `GET /app` & `/static/sim_viewer/*`
- `GET /visualizer` serves the locally bundled Three.js 3D viewer (`three.min.js`, `OrbitControls.js`, `index.html`). Embedded Android views load `/visualizer?embedded=1` and receive authenticated state updates pushed from Flutter; no commands can be issued from the viewer HTML.
- `GET /app` serves the static Web Control & Voice Center HTML (`static/control_app/index.html`) supporting English/Arabic text/WebSpeech, MoveIt Tasks (`WAKE_UP`, `PICK_OBJECT`, `PLACE_OBJECT`, `SLEEP`), manual directional buttons, E-Stop/Reset, and embedded `/visualizer?embedded=1`. Bearer auth is required before connecting to `/ws/simulator` or calling `/robot/*`, `/command*`, or `/stop`.

### Simulator-Only Control Endpoints (Mounted ONLY when `ROBOT_ADAPTER_MODE=simulator`)
- `GET /simulator/state` — inspect simulator state.
- `POST /simulator/fault` — inject disconnect (`connected`), delay (`simulated_delay_seconds`), or failures (`fail_next_command`, `always_fail`).
- `POST /simulator/reset` — reset simulated pose, clear faults, and release simulated E-Stop latch.

---

## 3. Uniform Error Structure & Codes

All errors return structured JSON:
```json
{
  "error_code": "UNKNOWN_COMMAND",
  "message": "Command 'SPIN_FAST' is not in the approved allowlist.",
  "details": {},
  "execution_mode": "SIMULATION",
  "is_simulated": true,
  "request_id": null,
  "timestamp": "2026-12-05T01:15:12Z"
}
```

| HTTP Status | `error_code` | Meaning |
|---|---|---|
| `401` | `MISSING_AUTH_TOKEN` / `INVALID_AUTH_TOKEN` | Missing or invalid Bearer token |
| `404` | `COMMAND_NOT_FOUND` / `SIMULATOR_DISABLED` | Unknown command ID or simulator route unavailable |
| `409` | `EMERGENCY_STOP_ACTIVE` / `ROBOT_BUSY` / `IDEMPOTENCY_CONFLICT` | E-Stop latched, command in progress, or conflicting `request_id` reuse |
| `422` | `UNKNOWN_COMMAND` / `DISALLOWED_PARAMETERS` / `MALFORMED_REQUEST` | Command outside allowlist, disallowed parameters, or invalid JSON schema |
| `501` | `ESTOP_RESET_UNSUPPORTED` | Active adapter cannot clear latched E-Stop remotely |
| `502` | `BRIDGE_AUTH_FAILED` / `BRIDGE_ERROR` | ROS 2 bridge rejected `EXTERNAL_ROBOT_TOKEN` or returned an unexpected error |
| `503` | `ROBOT_DISCONNECTED` / `HARDWARE_ADAPTER_NOT_CONFIGURED` / `AUTH_NOT_CONFIGURED` | Simulated/bridge disconnect, hardware gate incomplete (`ENABLE_HARDWARE_MODE` / URL / `EXTERNAL_ROBOT_TOKEN`), or missing server auth token |
| `504` | `COMMAND_TIMEOUT` / `BRIDGE_TIMEOUT` | Command exceeded `COMMAND_TIMEOUT_SECONDS` (or `HARDWARE_COMMAND_TIMEOUT_SECONDS` = `20s` default / `60s` in `run_voice_app.sh`; Flutter `/command` timeout is `65s`); includes `details.stop_confirmed` & `details.stop_message` |

See [BRIDGE_API.md](BRIDGE_API.md) for the downstream ROS 2 HTTP bridge contract used by `ExternalRobotAdapter`.

---

## 4. Refinements Beyond Initial Proposal

1. Added `GET /commands/{command_id}` to support `RobotAdapter.get_command_result()` and asynchronous status verification.
2. Mounted simulator fault/reset controls under `/simulator/*` strictly when `ROBOT_ADAPTER_MODE=simulator` so simulation controls never leak into real-hardware mode.
3. Added `request_id` idempotency support on `POST /command` to prevent duplicate physical/simulated moves on network retries.
