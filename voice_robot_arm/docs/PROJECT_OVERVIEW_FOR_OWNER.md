# VoiceRobotArm — Complete Project Overview for the Project Owner

Welcome! This manual explains how **VoiceRobotArm** works from top to bottom in plain, practical English. Every file name, endpoint, setting, and behavior described here comes directly from inspecting the current project in `voice_robot_arm` and Ahmed's ROS 2 repository (`https://github.com/Ahmednadi812/arm_ws`).

> **Current Status Policy:** Only **Simulation Mode** is active today (`ROBOT_ADAPTER_MODE=simulator`, `ENABLE_HARDWARE_MODE=false`). Real physical robot motion is **not** connected or enabled yet.

---

## 1. What Each Technology Does

| Component | Plain-English Explanation | Where It Lives / Runs |
|---|---|---|
| **Flutter Android App** | The mobile app on your phone. It captures your Arabic or English voice (or typed text), displays what was understood, asks you to confirm before anything moves, sends commands to the laptop, and embeds the live 3D simulation screen inside the app. | Phone (`flutter_app/`) |
| **FastAPI Backend** | The Python web server on your Windows laptop. It checks your API Bearer Token, converts speech text into an allowlisted command (`POST /command/interpret`), checks safety rules (`POST /command/validate`), coordinates execution (`POST /command`), serves the 3D web page (`GET /visualizer`), and streams live status updates (`WS /ws/simulator`). | Laptop (`backend/`) |
| **Python Simulator** | A lightweight pure-Python state machine (`LightweightRobotSimulator`). Instead of physical motors, it tracks simulated 5-joint angles (`joint_1` to `joint_5`), gripper open/closed state, workspace coordinates `(x, y, z)`, execution delays, simulated disconnects/faults, and software E-Stop latches—all bounded to the verified joint limits from Ahmed's URDF. | Laptop (`simulator/`) |
| **Three.js Visualizer** | A read-only 3D web scene bundled locally inside FastAPI (`three.min.js`, `OrbitControls.js`, `index.html`). Both your laptop browser and the phone app's embedded **3D Simulation** tab display this same 3D model. It rotates the simulated joints visually using lightweight geometric shapes and **cannot** send movement commands back to the robot. | Served by Laptop (`backend/app/static/sim_viewer/`), rendered in Browser & Phone WebView |
| **WebSocket (`/ws/simulator`)** | A persistent live two-way data pipe between the laptop backend and the phone (or browser). Instead of the phone asking "what changed?" every second, the backend immediately pushes a `state_snapshot` JSON message whenever a simulated joint moves, E-Stop triggers, or simulator state resets. | Laptop ↔ Phone / Laptop Browser |
| **API Token (`API_AUTH_TOKEN`)** | A private secret password shared between your laptop `.env` file and your Android app. Without the matching token, FastAPI blocks all robot commands, validation endpoints, and WebSocket connections (`401` or `503`). | Stored in `.env` on Laptop & `FlutterSecureStorage` on Phone |
| **ROS 2** *(Future / Ahmed)* | Robot Operating System 2 — the middleware on Ahmed's robotics environment (typically Ubuntu Linux) that connects software nodes cleanly (sensors, planning, controllers, hardware drivers). You do **not** need ROS 2 on your Windows laptop right now. | Future Robot / ROS Host (Ahmed) |
| **MoveIt 2** *(Future / Ahmed)* | The motion-planning brain inside ROS 2 (`arm_moveit`). It takes a target pose/group state, computes collision-free joint trajectories respecting velocity/acceleration limits, and sends trajectories to `ros2_control`. | Future Robot / ROS Host (Ahmed) |
| **`ros2_control`** *(Future / Ahmed)* | The ROS 2 controller layer (`arm_controller`, `gripper_controller`, `joint_state_broadcaster`) that streams trajectory points to either a Gazebo simulator plugin or a real C++ hardware interface plugin (`armInterface`). | Future Robot / ROS Host (Ahmed) |
| **Arduino Firmware** *(Future / Ahmed)* | Embedded C/C++ code running on the microcontroller board connected over USB serial (configured in Ahmed's Xacro as `/dev/ttyACM0`) that drives actual motors/servos, reads feedback if present, and handles low-level hardware safety. *(Not yet uploaded to `arm_ws`.)* | Physical Robot Microcontroller (Ahmed) |

---

## 2. How Everything Communicates

### 2.1 Simple Architecture Diagram

```text
┌──────────────────────────────────────────────────────────┐
│                  ANDROID PHONE (Bassam)                  │
│  ┌─────────────────────────┐  ┌───────────────────────┐  │
│  │ Voice Control Tab       │  │ 3D Simulation Tab     │  │
│  │ - Mic / Speech-to-Text  │  │ - Embedded WebView    │  │
│  │ - Bilingual Text Preview│  │ - Joint Angle Chips   │  │
│  │ - Confirm & Execute Gate│  │ - E-Stop Bar (always) │  │
│  └───────────┬─────────────┘  └──────────▲────────────┘  │
└──────────────┼───────────────────────────┼───────────────┘
               │ REST + Bearer Token       │ WebSocket + HTTP (/visualizer)
               │ (Wi-Fi LAN or USB adb)    │
┌──────────────▼───────────────────────────┴───────────────┐
│                 WINDOWS LAPTOP (Bassam)                  │
│  ┌────────────────────────────────────────────────────┐  │
│  │ FastAPI Backend (backend/)                         │  │
│  │  Auth (API_AUTH_TOKEN) -> Bilingual NLU            │  │
│  │  -> CommandAllowlistValidator -> CommandService    │  │
│  └────────────────────────┬───────────────────────────┘  │
│                           │ RobotAdapter Contract        │
│             ┌─────────────┴─────────────┐                │
│             ▼                           ▼                │
│  [ACTIVE] SimulatorRobotAdapter   [LOCKED] ExternalStub  │
│  -> simulator/ (5-DOF State)      -> 503 Unconfigured    │
│  -> Three.js /visualizer + WS     -> Future ROS 2 Bridge │
└──────────────────────────────────────────────────────────┘
```

### 2.2 Step-by-Step Real Command Lifecycle

Every voice or typed command moves strictly through these tracked states (`CommandLifecycleState`):

```text
IDLE
  │  (User taps microphone -> runtime RECORD_AUDIO check)
  ▼
LISTENING  ──(Android sends partial words as you speak)──► TRANSCRIBING
                                                               │
  ┌────────────────────────────────────────────────────────────┘
  │  (Important: spoken partial words NEVER move the robot!)
  ▼
INTERPRETING
  │  1. Local VoiceCommandInterpreter checks rules
  │  2. Backend POST /command/interpret checks EN/AR rules (non-executing)
  ▼
VALIDATING
  │  Backend POST /command/validate runs CommandAllowlistValidator (non-executing)
  ▼
AWAITING_CONFIRMATION  ◄── SAFETY GATE: Nothing moves until you tap "Confirm & Execute"
  │
  │  (User taps Confirm & Execute -> sends POST /command with unique UUID request_id)
  ▼
EXECUTING
  │  Simulator or Future Robot executes safely within timeout
  ├───────────────────────┬──────────────────────────┐
  ▼                       ▼                          ▼
COMPLETED              FAILED                  CONNECTION_LOST
(Live 3D & UI          (Rejected / Fault /     (Network dropped mid-flight;
 update via WS)         E-Stop active)          requires status refresh first)
```

### 2.3 Simulation Mode (Active Today)

```text
Phone App ──(POST /command MOVE_LEFT)──► FastAPI ──► SimulatorRobotAdapter
                                                          │
                                                          ▼
Phone 3D Tab ◄──(WS state_snapshot)── FastAPI ◄── LightweightRobotSimulator
 & Browser                                        (updates joint_1 = +0.35 rad,
 (/visualizer)                                     clamped inside [-pi/2, +pi/2])
```

### 2.4 Future Hardware Mode (Disabled Until Ahmed's Integration Is Complete)

```text
Android App ──► FastAPI ──► Validation / Safety ──► Verified ROS 2 Hardware Adapter
  (Same UI,      (Auth &       (Allowlist, UUID,       (Explicit API contract from Ahmed)
   Voice, Confirm) NLU)         No auto-replay)               │
                                                              ▼
                                                  ROS 2 Bridge / MoveIt 2
                                                     │
                                                     ▼
                                                  ros2_control (armInterface)
                                                     │
                                                     ▼
                                                  Arduino & Physical Arm Motors
```

---

## 3. Where Everything Runs

| Software / Hardware Piece | Phone | Laptop | Robot / ROS Computer | Notes |
|---|---|---|---|---|
| Flutter App (`com.example.voice_robot_arm`) | Yes | Compiles APK here | No | Android-only target |
| Google Android `RecognitionService` | Yes | No | No | Native Android speech-to-text |
| FastAPI Server (`uvicorn`) | No | Yes | No | Runs inside `backend/.venv` |
| Python Simulator (`simulator/`) | No | Yes | No | Starts automatically inside FastAPI |
| Three.js HTML/JS Assets (`/static/sim_viewer/`) | Displayed in WebView | Hosted here (+ browser) | No | Bundled offline inside `backend/` |
| ROS 2 + MoveIt 2 + `ros2_control` | No | No (not installed) | Yes *(Future)* | Managed by Ahmed on Linux/robot host |
| Arduino Firmware & Robotic Arm Hardware | No | No | Yes *(Future)* | Managed by Ahmed |

---

## 4. Bassam vs. Ahmed Responsibilities

- **Bassam owns:** Flutter Android app, runtime mic permissions, Android `speech_to_text`, English + Arabic/Egyptian NLU, command allowlist validation, FastAPI backend, API Bearer authentication, Python 5-DOF simulator, Three.js visualizer, WebSocket live sync, Android/backend tests, and owner/integration documentation.
- **Ahmed owns:** `arm_ws` URDF/Xacro + STL mesh license resolution, ROS 2 workspace packages & launch setup, MoveIt 2 config, `ros2_control` controller fixes (`joint_5` mimic alignment), writing the missing C++ `armInterface` hardware plugin, writing/documenting the Arduino firmware, physical E-Stop wiring, and defining the authenticated ROS 2 hardware bridge API.

---

## 5. Five Terms You Must Never Confuse

1. **Software Simulation (`simulator/engine.py`):** Pure Python math tracking state rules (`IDLE`, `EXECUTING`, `OPEN`/`CLOSED`, `(x, y, z)`, clamped `joint_1..5` radian values), delays, disconnect flags, and E-Stop behavior. **No physics engine is involved.**
2. **3D Visualization (`backend/app/static/sim_viewer/index.html`):** Visual Three.js WebGL drawing of those simulated joint angles using **geometric placeholders** (cylinders and boxes placed at Ahmed's verified `arm.urdf.xacro` offsets and rotation axes—not the 14 STL mesh files from `arm_ws`, because `arm_ws` lacks a repository `LICENSE` file). It shows what the simulator says the angles are; it does **not** simulate physics.
3. **Physics Simulation (e.g., Gazebo / Ignition in Ahmed's `arm_ws`):** Full rigid-body simulation with gravity, mass, inertia, motor friction, and link collisions. Our Windows laptop does **not** run Gazebo.
4. **ROS Mock Hardware (`ros2_control` fake/mock component or RViz preview):** Running Ahmed's actual ROS 2 + MoveIt 2 planners against simulated controllers in Linux before powering real motors.
5. **Physical Hardware:** Real motors, power supply, Arduino microcontroller, `/dev/ttyACM0` serial cable, and physical E-Stop switch moving a physical arm in the real world.

### What the Current Simulator Can vs. Cannot Prove

- **CAN prove:** Microphone permission handling, Arabic (`ar_EG`) and English (`en_US`) speech integration behavior, deterministic phrase-to-command interpretation, backend allowlist rejection of dangerous/unsupported phrases, user confirmation gate before movement, API Token fail-closed security, duplicate command idempotency, URDF joint limit clamping in software, live WebSocket synchronization between laptop and phone UI/3D view, and disconnect/E-Stop UI recovery.
- **CANNOT prove:** Whether physical motors have enough torque, whether servos spin in the positive vs. negative URDF direction, whether the physical arm collides with a table, Arduino serial stability, electrical power/brownout safety, or physical hardware emergency-stop cutoff.
