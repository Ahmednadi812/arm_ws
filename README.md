<p align="center">
  <img src="https://img.shields.io/badge/ROS%202-Humble%20%7C%20Iron-blue?logo=ros&logoColor=white" alt="ROS 2"/>
  <img src="https://img.shields.io/badge/Gazebo-Ignition%20%7C%20Sim-orange?logo=gazebo&logoColor=white" alt="Gazebo"/>
  <img src="https://img.shields.io/badge/MoveIt%202-Motion%20Planning-green" alt="MoveIt 2"/>
  <img src="https://img.shields.io/badge/Arduino-Serial%20Hardware-00979D?logo=arduino&logoColor=white" alt="Arduino"/>
  <img src="https://img.shields.io/badge/FastAPI-Voice%20Gateway-009688?logo=fastapi&logoColor=white" alt="FastAPI"/>
  <img src="https://img.shields.io/badge/Flutter-Android%20App-02569B?logo=flutter&logoColor=white" alt="Flutter"/>
  <img src="https://img.shields.io/badge/License-MIT-yellow" alt="License"/>
</p>

# 🤖 Robotic Arm Workspace (`arm_ws`)

A complete, end-to-end **ROS 2** robotics workspace for modeling, simulating, planning, and controlling a **5-DOF robotic manipulator** with a parallel gripper — featuring full **Gazebo Sim physics**, **MoveIt 2 motion planning**, **real Arduino serial hardware via `ros2_control`**, and the integrated **VoiceRobotArm** bilingual (Arabic / English) **Web & Flutter Android Control App**.

---

## 📑 Table of Contents

- [End-to-End Architecture](#-end-to-end-architecture)
- [Workspace Packages & Components](#-workspace-packages--components)
- [Prerequisites & First-Time Setup](#-prerequisites--first-time-setup)
- [Part 1: Running on Simulation (Step-by-Step)](#-part-1-running-on-simulation-step-by-step)
- [Part 2: Running on Real Hardware (Step-by-Step)](#-part-2-running-on-real-hardware-step-by-step)
- [Command Reference & APIs](#-command-reference--apis)
- [Directory Structure](#-directory-structure)
- [Robot Kinematic Specification](#-robot-kinematic-specification)
- [Troubleshooting](#-troubleshooting)
- [License](#-license)

---

## 🏗 End-to-End Architecture

```mermaid
flowchart TB
    subgraph Clients["Control Clients"]
        WEB["Desktop Web Control & Voice UI<br/>GET /app (Arabic / English)"]
        VIZ["3D Three.js Twin<br/>GET /visualizer"]
        APP["Flutter Android App<br/>voice_robot_arm/flutter_app"]
    end

    subgraph Gateway["VoiceRobotArm Gateway (:8000)"]
        API["FastAPI Backend + WS /ws/simulator<br/>ExternalRobotAdapter (Bearer Auth)"]
    end

    subgraph ROS2["ROS 2 Humble Stack (arm_ws/src)"]
        BRIDGE["ros2_voice_bridge.py (:8100)<br/>FollowJointTrajectory + /joint_states"]
        MOVEIT["MoveIt 2 (move_group)<br/>KDL + OMPL + RViz2"]
        TASK["task_server_node (/task_server)<br/>alexa_interface.py (:5000) & angles_converter"]
        CTRL["ros2_control<br/>arm_controller & gripper_controller (100 Hz)"]
    end

    subgraph Target["Execution Target"]
        SIM["Gazebo Simulation<br/>ign_ros2_control / IgnitionSystem (is_sim:=True)"]
        HW["Real Hardware Plugin<br/>arm_controller/armInterface (libserial, is_sim:=False)"]
        ARD["Arduino + 4x Servos<br/>robot_control.ino (115200 baud, Pins 8/9/10/11)"]
    end

    WEB & VIZ & APP -->|"HTTP REST + WebSocket"| API
    API -->|"Authenticated HTTP (:8100)"| BRIDGE
    BRIDGE -->|"FollowJointTrajectory"| CTRL
    TASK -->|"MoveIt Action"| MOVEIT
    MOVEIT -->|"FollowJointTrajectory"| CTRL
    CTRL -->|"Simulation"| SIM
    CTRL -->|"Real Robot"| HW
    HW -->|"Serial /dev/ttyACM0"| ARD
```

```text
Clients (Web UI :8000/app | 3D Twin :8000/visualizer | Flutter Android App)
        │  HTTP + WebSocket (Bearer API_AUTH_TOKEN)
        ▼
FastAPI Gateway (:8000, ExternalRobotAdapter)
        │  Authenticated HTTP (:8100, Bearer EXTERNAL_ROBOT_TOKEN)
        ▼
ROS 2 HTTP Bridge (ros2_voice_bridge.py) ◄──── MoveIt 2 (move_group + task_server_node)
        │  FollowJointTrajectory & /joint_states
        ▼
ros2_control (arm_controller + gripper_controller @ 100 Hz)
        ├──► [Simulation] Gazebo IgnitionSystem (is_sim:=True)
        └──► [Hardware]   arm_controller/armInterface (libserial, is_sim:=False)
                              └──► Arduino robot_control.ino (115200 baud, Pins 8, 9, 10, 11)
```

---

## 📦 Workspace Packages & Components

| Component | Path | Responsibility |
|---|---|---|
| **`arm_description`** | `src/arm_description/` | URDF/Xacro model (`arm.urdf.xacro`), 14 STL meshes, RGB camera, RViz & Gazebo (`headless` support) |
| **`arm_controller`** | `src/arm_controller/` | `ros2_control` YAML (`100 Hz`), `controller.launch.py`, `slider_control.py`, and C++ `arm_controller/armInterface` serial plugin |
| **`arm_moveit`** | `src/arm_moveit/` | MoveIt 2 SRDF (`arm`, `gripper`), KDL kinematics, Pilz & joint limits, `moveit.rviz`, `move_group` launch |
| **`arm_msgs`** | `src/arm_msgs/` | Custom `ArmTask.action`, `EulerToQuaternion.srv`, and `QuaternionToEuler.srv` |
| **`arm_remote`** | `src/arm_remote/` | C++ `task_server_node` (`MoveIt 2`), `angles_converter`, Flask/Alexa `alexa_interface.py` (`:5000`), and `ros2_voice_bridge.py` (`:8100`) |
| **`arm_firmware`** | `src/arm_firmware/` | Arduino sketches (`robot_control.ino`, serial test sketches) and ROS 2 Python serial test nodes |
| **`arm_bringup`** | `src/arm_bringup/` | Unified `simulated_robot.launch.py` and `real_robot.launch.py` |
| **`voice_robot_arm`** | `voice_robot_arm/` | FastAPI gateway (`:8000`), bilingual EN/AR NLU, Web Control & Voice UI (`/app`), Three.js 3D twin (`/visualizer`), and Flutter Android app |
| **`run_voice_app.sh`** | `run_voice_app.sh` | Portable launcher starting `uvicorn` with `.env.hardware` (auto-generates tokens if missing) |

---

## 📋 Prerequisites & First-Time Setup

### 1. System & ROS 2 Humble Packages

Tested on **Ubuntu 22.04** with **ROS 2 Humble**:

```bash
sudo apt update && sudo apt install -y \
  python3-pip python3-venv \
  libserial-dev python3-serial python3-flask \
  ros-humble-xacro \
  ros-humble-robot-state-publisher \
  ros-humble-joint-state-publisher-gui \
  ros-humble-rviz2 \
  ros-humble-ros-gz-sim \
  ros-humble-ros-gz-bridge \
  ros-humble-controller-manager \
  ros-humble-joint-trajectory-controller \
  ros-humble-joint-state-broadcaster \
  ros-humble-moveit \
  ros-humble-moveit-configs-utils \
  ros-humble-ign-ros2-control
```

> **Note:** `voice_robot_arm/backend/requirements.txt` requires **Python 3.11+** (while Ubuntu 22.04 system `python3` is 3.10 for ROS 2 Humble). Make sure Python 3.11, 3.12, or 3.13 (e.g., `python3.11` or Conda) is available for `voice_robot_arm/.venv`.

### 2. Clone & Build the ROS 2 Workspace

```bash
cd ~
git clone https://github.com/Ahmednadi812/arm_ws.git
cd arm_ws

source /opt/ros/humble/setup.bash
rosdep install --from-paths src --ignore-src -r -y
colcon build
source install/setup.bash
```

### 3. Set Up the `voice_robot_arm` Virtual Environment

```bash
cd ~/arm_ws/voice_robot_arm
python3.11 -m venv .venv   # or python3.13 / your Python >=3.11 binary
./.venv/bin/pip install --upgrade pip
./.venv/bin/pip install -r backend/requirements.txt
```

Run the backend unit tests (isolating from ROS 2 Python 3.10 `PYTHONPATH`):

```bash
cd ~/arm_ws/voice_robot_arm
env -u PYTHONPATH ./.venv/bin/pytest -q
```

### 4. Configure Environment Tokens (`.env.hardware`)

On first run, `./run_voice_app.sh` automatically generates `voice_robot_arm/.env.hardware` with secure random tokens (`API_AUTH_TOKEN` and `EXTERNAL_ROBOT_TOKEN`) and sets:

```dotenv
HOST=0.0.0.0
PORT=8000
ROBOT_ADAPTER_MODE=external
ENABLE_HARDWARE_MODE=true
EXTERNAL_ROBOT_BASE_URL=http://127.0.0.1:8100
EXTERNAL_ROBOT_TIMEOUT_SECONDS=60.0
HARDWARE_COMMAND_TIMEOUT_SECONDS=60.0
```

> **Important:** `config.py` enforces `EXTERNAL_ROBOT_TIMEOUT_SECONDS <= 60.0`. Never commit `.env` or `.env.hardware` (both are gitignored).

---

## 🎮 Part 1: Running on Simulation (Step-by-Step)

### Step 1 — Terminal 1: Launch the ROS 2 Simulation Stack

```bash
source /opt/ros/humble/setup.bash
source ~/arm_ws/install/setup.bash
ros2 launch arm_bringup simulated_robot.launch.py
```

This starts:
1. **Gazebo Sim** with the 5-DOF `arm` robot + `ign_ros2_control` + RGB camera bridge
2. **`ros2_control`** (`joint_state_broadcaster`, `arm_controller`, `gripper_controller` @ 100 Hz)
3. **MoveIt 2** (`move_group`) + **RViz2** (`moveit.rviz`)
4. **Remote Nodes:** `task_server_node`, `angles_converter`, `alexa_interface.py` (`:5000`), and `ros2_voice_bridge.py` (`127.0.0.1:8100`)

Useful optional arguments:
- `headless:=True` — Run Gazebo server only (`-s`) without Gazebo GUI
- `use_rviz:=False` — Skip launching RViz2
- `use_alexa:=False` — Skip launching port 5000 Flask/Alexa node
- `use_voice_bridge:=False` — Skip launching port 8100 ROS 2 bridge

### Step 2 — Terminal 2: Launch the VoiceRobotArm Backend

```bash
cd ~/arm_ws
./run_voice_app.sh
```

The terminal prints the exact tokenized URL, for example:
`VoiceRobotArm Web UI: http://127.0.0.1:8000/app#token=<API_AUTH_TOKEN>`

### Step 3 — Control the Simulated Robot (4 Ways)

#### Option A: Desktop Web Control & Voice UI (`/app`)
Open the printed URL `http://127.0.0.1:8000/app#token=<API_AUTH_TOKEN>` in Chrome/Edge:
- **Voice or Text NLU (`ar-EG` / `en-US`):** Click **🎤 Speak** or type e.g. `حرك شمال` / `move left`, click **Interpret** (`POST /command/interpret`), review the preview, then click **Confirm & Execute** (`POST /command`).
- **Manual Pad:** Direct buttons for `MOVE_LEFT`, `MOVE_RIGHT`, `MOVE_UP`, `MOVE_DOWN`, `MOVE_FORWARD`, `MOVE_BACKWARD`, `OPEN_GRIPPER`, `CLOSE_GRIPPER`, `HOME`.
- **Safety:** **🛑 EMERGENCY STOP** (`POST /stop`) and **Reset E-Stop** (`POST /robot/estop/reset`).
- **Live 3D Twin:** Embedded `/visualizer?embedded=1` + real-time joint telemetry over `WS /ws/simulator`.

#### Option B: Flutter Android Mobile App (`voice_robot_arm/flutter_app`)
1. Build/install the Android app from `voice_robot_arm/flutter_app` (`flutter build apk` / `flutter install`).
2. Find your Linux host LAN IP (`hostname -I`, e.g., `192.168.1.8`), or tunnel over USB (`adb reverse tcp:8000 tcp:8000` and use `127.0.0.1`).
3. In the Android app **Settings**:
   - **Backend URL / IP:** `http://192.168.1.8:8000` (ensure `CORS_ALLOWED_ORIGINS` / firewall allows port `8000`)
   - **API Bearer Token:** copy `API_AUTH_TOKEN` from `voice_robot_arm/.env.hardware`
4. Tap **Test Connection** -> **Save & Connect**.

#### Option C: MoveIt 2 Predefined Tasks (`ArmTask` Action CLI & Port 5000)

```bash
# Task 0 = Home (open gripper), 1 = Pick (close gripper), 2 = Sleep (close gripper)
ros2 action send_goal /task_server arm_msgs/action/ArmTask "{task_number: 1}" --feedback

# Or via HTTP on port 5000:
curl -X POST http://127.0.0.1:5000/task/1
```

#### Option D: Standalone RViz / Slider Visualization

```bash
ros2 launch arm_description display.launch.py
# Or launch controllers with slider GUI:
ros2 launch arm_controller slider_controller.launch.py
```

---

## 🔌 Part 2: Running on Real Hardware (Step-by-Step)

### Step 1 — Hardware Wiring & Power Supply Safety

1. **Servo Pin Mapping on Arduino:**
   | Joint | Axis / Function | Arduino Pin | URDF Range (rad) | Start Angle |
   |---|---|---|---|---|
   | `joint_1` | Base (`b`) | **Pin `8`** | `[-π/2, +π/2]` | `90°` |
   | `joint_2` | Shoulder (`s`) | **Pin `9`** | `[-π/2, +π/2]` | `90°` |
   | `joint_3` | Elbow (`e`) | **Pin `10`** | `[-π/2, +π/2]` | `90°` |
   | `joint_4` | Gripper (`g`) | **Pin `11`** | `[-π/2, 0.0]` | `0°` |

2. **Power Safety:**
   - Power all 4 servos from an **external regulated 5V–6V DC power supply** (never draw servo motor current from the Arduino 5V pin or laptop USB port).
   - Connect **Common Ground (GND)** between the external servo power supply and the Arduino `GND` pin.
   - Keep a **physical power cutoff / hardware E-Stop switch** in series with the servo supply within arm's reach before powering up.

### Step 2 — Upload the Arduino Firmware

1. Open `src/arm_firmware/firmware/robot_control/robot_control.ino` in the **Arduino IDE**.
2. Select your Arduino board and serial port (`/dev/ttyACM0`).
3. Click **Upload**.
4. Serial protocol used at **`115200` baud** between `arm_controller/armInterface` and `robot_control.ino`:
   ```text
   b090,s090,e090,g000,
   ```
   *(Zero-padded 3-digit angles `[000..180]` for `b` Base, `s` Shoulder, `e` Elbow, `g` Gripper).*

### Step 3 — Serial Port Permissions & Sanity Check on Linux

1. Plug in the Arduino over USB and verify the device path:
   ```bash
   ls -l /dev/ttyACM0
   ```
2. Grant permanent serial port access (log out and back in once after running):
   ```bash
   sudo usermod -aG dialout $USER
   ```
3. *(Optional)* Verify serial connectivity before launching `ros2_control`:
   ```bash
   source /opt/ros/humble/setup.bash
   source ~/arm_ws/install/setup.bash
   ros2 run arm_firmware simple_serial_transmitter.py
   ```

### Step 4 — Terminal 1: Launch the Real Robot ROS 2 Stack

```bash
source /opt/ros/humble/setup.bash
source ~/arm_ws/install/setup.bash
ros2 launch arm_bringup real_robot.launch.py
```

This passes `is_sim:=False` so:
- `arm_ros2_control.xacro` loads the C++ plugin **`arm_controller/armInterface`** (`libserial`, `/dev/ttyACM0` @ `115200` baud)
- `ros2_control_node`, `joint_state_broadcaster`, `arm_controller`, and `gripper_controller` start
- **MoveIt 2** (`move_group` + RViz2), `task_server_node`, and `ros2_voice_bridge.py` (`127.0.0.1:8100`) start

### Step 5 — Terminal 2: Start `VoiceRobotArm` & Operate Under Supervision

```bash
cd ~/arm_ws
./run_voice_app.sh
```

1. Open `http://127.0.0.1:8000/app#token=<API_AUTH_TOKEN>` (or connect the Flutter Android app to `http://<LAN_IP>:8000`).
2. Confirm status badges show **`MODE: HARDWARE (external_ros2_bridge)`**, **`MOTION: IDLE`**, and **`WS: LIVE`**.
3. Start with a small step command (`OPEN_GRIPPER` or `MOVE_LEFT`) while keeping your hand near the physical power cutoff.
4. Test **🛑 EMERGENCY STOP** (cancels active `FollowJointTrajectory` goals and latches software E-Stop until **Reset E-Stop** is clicked).

---

## 🎯 Command Reference & APIs

### VoiceRobotArm Allowlisted Commands (`POST /command` & `/command/interpret`)

| Command ID | Joint Motion | English Examples | Arabic Examples (`ar-EG` / MSA) |
|---|---|---|---|
| `MOVE_LEFT` | `joint_1 += 0.35 rad` | `move left`, `turn left` | `حرك شمال`, `حرك لليسار` |
| `MOVE_RIGHT` | `joint_1 -= 0.35 rad` | `move right`, `turn right` | `حرك يمين`, `حرك لليمين` |
| `MOVE_UP` | `joint_3 += 0.25 rad` | `move up`, `raise arm` | `ارفع الذراع`, `اطلع لفوق` |
| `MOVE_DOWN` | `joint_3 -= 0.25 rad` | `move down`, `lower arm` | `نزل الذراع`, `انزل لتحت` |
| `MOVE_FORWARD` | `joint_2 -= 0.25 rad` | `move forward`, `go forward` | `حرك للامام`, `اطلع لقدام` |
| `MOVE_BACKWARD` | `joint_2 += 0.25 rad` | `move backward`, `go back` | `حرك للخلف`, `ارجع لورا` |
| `OPEN_GRIPPER` | `joint_4 = -1.05 rad` (`joint_5 = +1.05`) | `open gripper`, `release` | `افتح الجريبر`, `افتح اليد` |
| `CLOSE_GRIPPER` | `joint_4 = 0.0 rad` (`joint_5 = 0.0`) | `close gripper`, `grab` | `اقفل الجريبر`, `اقفل اليد` |
| `HOME` | `joint_1..3 = 0.0 rad` | `home`, `reset arm` | `ارجع للوضع الرئيسي`, `هوم` |
| `WAKE_UP` | MoveIt Task `0` (`0,0,0` + open `-0.7`) | `wake up`, `wakeup`, `weekup`, `task 0` | `اصحى`, `استعد`, `تاسك 0` |
| `PICK_OBJECT` | MoveIt Task `1` (`-1.14,-0.6,-0.07` + close `0`) | `pick pen`, `pick up`, `grab pen`, `task 1` | `امسك القلم`, `التقط القلم`, `شيل القلم`, `تاسك 1` |
| `PLACE_OBJECT` | MoveIt Task `3` (`0.7,-0.45,-0.25` + open `-0.7`) | `place pen`, `put down`, `release pen`, `task 3` | `سيب القلم`, `حط القلم`, `ضع القلم`, `تاسك 3` |
| `SLEEP` | MoveIt Task `2` (`-1.57,0,-0.9` + close `0`) | `sleep`, `go to sleep`, `park arm`, `task 2` | `نيم الذراع`, `وضع النوم`, `نام`, `تاسك 2` |
| `STOP` | Immediate E-Stop latch | `stop`, `emergency stop` | `قف`, `توقف طوارئ` |

### MoveIt 2 Predefined Tasks (`/task_server` & Port `5000`)

| `task_number` | Pose | Arm `(joint_1, joint_2, joint_3)` rad | Gripper `(joint_4, joint_5)` rad |
|---|---|---|---|
| `0` | **Wake Up / Home** (Open Gripper) | `(0.0, 0.0, 0.0)` | `(-0.7, 0.7)` |
| `1` | **Pick / Grab Pen** (Close Gripper) | `(-1.14, -0.60, -0.07)` | `(0.0, 0.0)` |
| `2` | **Sleep** (Close Gripper) | `(-1.57, 0.0, -0.90)` | `(0.0, 0.0)` |
| `3` | **Place / Release Pen** (Open Gripper) | `(0.70, -0.45, -0.25)` | `(-0.7, 0.7)` |

### Euler / Quaternion Conversion Services (`angles_converter`)

```bash
ros2 service call /euler_to_quaternion arm_msgs/srv/EulerToQuaternion "{roll: 0.0, pitch: 0.0, yaw: 1.5708}"
ros2 service call /quaternion_to_euler arm_msgs/srv/QuaternionToEuler "{x: 0.0, y: 0.0, z: 0.7071, w: 0.7071}"
```

---

## 📂 Directory Structure

```text
arm_ws/
├── LICENSE
├── README.md
├── .gitignore
├── run_voice_app.sh
├── src/
│   ├── arm_bringup/
│   │   ├── launch/
│   │   │   ├── simulated_robot.launch.py
│   │   │   └── real_robot.launch.py
│   │   ├── CMakeLists.txt
│   │   └── package.xml
│   ├── arm_controller/
│   │   ├── arm_controller/slider_control.py
│   │   ├── config/arm_controllers.yaml
│   │   ├── include/arm_controller/arm_interface.hpp
│   │   ├── src/arm_interface.cpp
│   │   ├── launch/{controller.launch.py, slider_controller.launch.py}
│   │   ├── arm_controller.xml
│   │   ├── CMakeLists.txt
│   │   └── package.xml
│   ├── arm_description/
│   │   ├── launch/{display.launch.py, gazebo.launch.py}
│   │   ├── meshes/
│   │   ├── rviz/
│   │   ├── urdf/{arm.urdf.xacro, arm_gazebo.xacro, arm_ros2_control.xacro}
│   │   ├── CMakeLists.txt
│   │   └── package.xml
│   ├── arm_firmware/
│   │   ├── arm_firmware/{simple_serial_receiver.py, simple_serial_transmitter.py}
│   │   ├── firmware/
│   │   │   ├── robot_control/robot_control.ino
│   │   │   ├── simple_serial_receiver/simple_serial_receiver.ino
│   │   │   └── simple_serial_transmitter/simple_serial_transmitter.ino
│   │   ├── CMakeLists.txt
│   │   └── package.xml
│   ├── arm_moveit/
│   │   ├── config/{arm.srdf, initial_positions.yaml, joint_limits.yaml, kinematics.yaml, moveit.rviz, moveit_controllers.yaml, pilz_cartesian_limits.yaml}
│   │   ├── launch/moveit.launch.py
│   │   ├── CMakeLists.txt
│   │   └── package.xml
│   ├── arm_msgs/
│   │   ├── action/ArmTask.action
│   │   ├── srv/{EulerToQuaternion.srv, QuaternionToEuler.srv}
│   │   ├── CMakeLists.txt
│   │   └── package.xml
│   └── arm_remote/
│       ├── arm_remote/{alexa_interface.py, ros2_voice_bridge.py}
│       ├── launch/remote_interface.launch.py
│       ├── src/{angles_converter.cpp, task_server.cpp}
│       ├── CMakeLists.txt
│       └── package.xml
└── voice_robot_arm/
    ├── backend/
    │   ├── app/
    │   │   ├── adapters/{base.py, external_adapter.py, external_stub_adapter.py, simulator_adapter.py}
    │   │   ├── api/routes/{robot.py, simulator.py, system.py, visualizer.py, ws.py}
    │   │   └── static/{control_app/index.html, sim_viewer/index.html}
    │   └── requirements.txt
    ├── docs/
    ├── flutter_app/
    ├── simulator/
    ├── tests/
    └── .env.example
```

---

## 🔧 Robot Specification

| Property | Value |
|---|---|
| **Degrees of Freedom** | 5 (3 arm joints + 2 mimic gripper joints) |
| **Actuated Joints** | 4 (`joint_1`–`joint_4`; `joint_5` mimics `joint_4` with multiplier `-1`) |
| **Arm Joint Limits** | `[-π/2, +π/2]` rad (±90°) |
| **Gripper Joint Limits** | `joint_4`: `[-π/2, 0.0]` rad; `joint_5`: `[0.0, +π/2]` rad |
| **Max Effort / Velocity** | `30.0 N·m` / `10.0 rad/s` |
| **Sensor** | RGB camera (`rgb_camera`) bridged on `/image_raw` & `/camera_info` |
| **Kinematics Solver** | KDL (`position_only_ik: True`) |

---

## 🛠 Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Gazebo GUI crashes with `QGLXContext: Failed to create dummy context` / `Failed to create OpenGL context` | Hybrid Intel + NVIDIA laptop with `prime-select` on `nvidia` while NVIDIA driver isn't loaded | Switch to Intel GPU (`sudo prime-select intel`) and reboot, or repair NVIDIA drivers (`sudo ubuntu-drivers autoinstall`), or run `headless:=True` |
| `ArmInterface` fails with `Something went wrong while interacting with port /dev/ttyACM0` | Arduino unplugged or missing `dialout` group permission | Plug Arduino in, check `ls -l /dev/ttyACM0`, run `sudo usermod -aG dialout $USER` and re-login |
| `pip install fastapi>=0.165.0` fails on Ubuntu 22.04 `python3` | Ubuntu 22.04 default `python3` is 3.10; FastAPI 0.165+ requires Python >=3.11 | Create `voice_robot_arm/.venv` using Python 3.11+ (`python3.11` or Conda) |
| `pytest` crashes with `ModuleNotFoundError: No module named 'yaml'` in `launch_testing` | Sourced ROS 2 `PYTHONPATH` leaks Python 3.10 plugins into the Python 3.11+ venv | Run `env -u PYTHONPATH ./.venv/bin/pytest -q` (already handled inside `run_voice_app.sh`) |
| `POST /command` returns `409 EMERGENCY_STOP_ACTIVE` | Software E-Stop was triggered and latched | Click **Reset E-Stop** in the UI or call `POST /robot/estop/reset` |
| Address already in use on port `8000` or `8100` | Previous backend or bridge process still running | Stop the older process (`pkill -f uvicorn` / `pkill -f ros2_voice_bridge`) and relaunch |

---

## 📄 License

This project is licensed under the MIT License — see [LICENSE](LICENSE).
