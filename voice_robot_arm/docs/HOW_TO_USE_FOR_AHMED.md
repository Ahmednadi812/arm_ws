# VoiceRobotArm — Quick How-To-Use & Testing Guide (For Ahmed)

This guide explains step-by-step how to run and test the integrated **VoiceRobotArm** Android app, Web Control UI, FastAPI gateway, and your **ROS 2 Humble** workspace (`arm_ws`) — first in **Gazebo simulation**, and then on **real hardware** under supervision.

---

## 1. How Everything Connects (Wi-Fi + USB)

```text
Android Phone (app-debug.apk)
       │  Same Wi-Fi (or Phone Mobile Hotspot)
       │  HTTP + WebSocket -> http://<UBUNTU_WIFI_IP>:8000
       ▼
Your Ubuntu 22.04 Laptop (arm_ws)
  ├── FastAPI Gateway (:8000 via ./run_voice_app.sh, bound to 0.0.0.0)
  └── ROS 2 Humble + MoveIt 2 + ros2_voice_bridge.py (private on 127.0.0.1:8100)
       │  USB Serial Cable (/dev/ttyACM0 @ 115200 baud)
       ▼
Arduino (robot_control.ino, Pins 8 / 9 / 10 / 11)
       │  PWM Signal + Common GND
       ▼
4x Servos ◄── External Regulated 5V–6V DC Supply + Physical Cutoff Switch
```

- **Phone ↔ Ubuntu Laptop:** Works directly over **Wi-Fi** (no USB cable needed for the phone).
- **Ubuntu Laptop ↔ Arduino:** Requires the **USB serial cable** (`/dev/ttyACM0`, `115200` baud).
- **Important Power Rule:** Do **NOT** power the 4 servo motors from the laptop USB port or the Arduino `5V` pin. Power servos from an external regulated `5V–6V` DC supply with **Common Ground (GND)** to the Arduino and a **physical power cutoff switch** in reach.

---

## 2. First-Time Setup on Ubuntu (`arm_ws`)

### A. Get the Latest Integrated Code & Build ROS 2

Once Bassam pushes `bassam/bridge-flutter-integration` (or after merging into `feat/ros2-hardware-voice-integration`), pull it and build:

```bash
cd ~/arm_ws
git fetch origin
git checkout bassam/bridge-flutter-integration   # or your merged branch
git pull

source /opt/ros/humble/setup.bash
colcon build
source install/setup.bash
```

### B. Ensure the Python 3.11+ Virtualenv Exists for FastAPI

`voice_robot_arm` uses Python 3.11+ (isolated from ROS 2 Humble's Python 3.10):

```bash
cd ~/arm_ws/voice_robot_arm
python3.11 -m venv .venv
./.venv/bin/pip install --upgrade pip
./.venv/bin/pip install -r backend/requirements.txt
```

*(Skip this step if `~/arm_ws/voice_robot_arm/.venv` or `backend/.venv` is already created.)*

### C. Find Your Ubuntu Wi-Fi IP & Allow Port `8000`

```bash
hostname -I
```

Note the Wi-Fi IPv4 address (for example `192.168.1.12`).

If Ubuntu Firewall (`ufw`) is enabled, allow port `8000` on your local network:

```bash
sudo ufw status
# Only if ufw is active:
sudo ufw allow 8000/tcp
```

> **Tip:** If lab/university Wi-Fi blocks phone-to-laptop traffic (client isolation), turn on your phone's **Mobile Hotspot** and connect the Ubuntu laptop to it, then run `hostname -I` again.

---

## 3. Install the Android App on Your Phone

Bassam will send you the **Debug APK**:
- File: `app-debug.apk` (from `voice_robot_arm/flutter_app/build/app/outputs/flutter-apk/app-debug.apk`)

> **Why Debug APK?** Android release builds block cleartext `http://192.168.x.x:8000` over local Wi-Fi (`network_security_config.xml`). The Debug APK intentionally permits local LAN HTTP for testing.

1. Copy `app-debug.apk` to your Android phone and tap it to install *(allow "Install from unknown sources" if prompted)* — or install over USB with:
   ```bash
   adb install -r app-debug.apk
   ```
2. Open **VoiceRobotArm** on the phone and grant **Microphone permission** when asked.

---

## 4. Stage 1 — Test in Gazebo Simulation First (Recommended Before Hardware)

Always test the full voice + phone + ROS 2 bridge flow in Gazebo **before** powering physical servos.

### Terminal 1 — Start ROS 2 + Gazebo + MoveIt 2 + Voice Bridge (`:8100`)

```bash
source /opt/ros/humble/setup.bash
source ~/arm_ws/install/setup.bash
ros2 launch arm_bringup simulated_robot.launch.py
```

Wait until Gazebo, `arm_controller`, `gripper_controller`, `move_group`, and `ros2_voice_bridge.py` (`http://127.0.0.1:8100`) are running.

### Terminal 2 — Start VoiceRobotArm FastAPI Gateway (`:8000`)

```bash
cd ~/arm_ws
./run_voice_app.sh
```

What `./run_voice_app.sh` does automatically:
- Creates `voice_robot_arm/.env.hardware` on first run with random `API_AUTH_TOKEN` and `EXTERNAL_ROBOT_TOKEN` (never commit this file).
- Sets `ROBOT_ADAPTER_MODE=external`, `ENABLE_HARDWARE_MODE=true`, `EXTERNAL_ROBOT_BASE_URL=http://127.0.0.1:8100`, `HARDWARE_COMMAND_TIMEOUT_SECONDS=60.0`, `EXTERNAL_ROBOT_TIMEOUT_SECONDS=60.0`.
- Prints the desktop Web Control UI link:
  `VoiceRobotArm Web UI: http://127.0.0.1:8000/app#token=<API_AUTH_TOKEN>`

Read your `API_AUTH_TOKEN` (you will paste this exact value into the Android app):

```bash
grep '^API_AUTH_TOKEN=' ~/arm_ws/voice_robot_arm/.env.hardware
```

### Connect the Android App Over Wi-Fi

1. Open **VoiceRobotArm** on your phone and tap the **Settings (gear)** icon.
2. Fill in:
   - **Laptop IP / Host:** Your Ubuntu Wi-Fi IP from `hostname -I` (e.g. `192.168.1.12`)
   - **Port:** `8000`
   - **API Bearer Token:** Paste `API_AUTH_TOKEN` from `voice_robot_arm/.env.hardware`
3. Tap **Test Connection**, then **Save & Connect**.
4. Confirm the status banner shows **Hardware Mode** (not Simulation Mode) and **Connected**.

*(Optional USB fallback if Wi-Fi is unavailable: plug phone into Ubuntu via USB, run `adb reverse tcp:8000 tcp:8000`, and enter `127.0.0.1` as the host in Settings.)*

### Test Commands (Phone or Desktop `/app`)

Every voice or typed command on the phone follows a safe confirmation flow:
**Speak or Type → Interpret → Preview Command → Tap "Confirm & Execute" → Robot Moves.**
Nothing executes automatically just from speaking.

Try these verified commands in **English (`en-US`)** or **Arabic / Egyptian Arabic (`ar-EG`)**:

| Command | Motion / MoveIt Task | Try Saying / Typing (EN) | Try Saying / Typing (AR / Egyptian) |
|---|---|---|---|
| `OPEN_GRIPPER` | `joint_4 = -1.05`, `joint_5 = +1.05` | `open gripper` | `افتح الماسك` / `افتح الجريبر` |
| `CLOSE_GRIPPER` | `joint_4 = 0.0`, `joint_5 = 0.0` | `close gripper` | `اقفل الماسك` / `امسك` |
| `MOVE_LEFT` | `joint_1 += 0.35 rad` | `move left` | `حرك شمال` / `لف شمال` |
| `MOVE_RIGHT` | `joint_1 -= 0.35 rad` | `move right` | `حرك يمين` / `لف يمين` |
| `MOVE_UP` | `joint_3 += 0.25 rad` | `move up` | `ارفع الذراع` / `اطلع لفوق` |
| `MOVE_DOWN` | `joint_3 -= 0.25 rad` | `move down` | `نزل الذراع` / `انزل لتحت` |
| `MOVE_FORWARD` | `joint_2 -= 0.25 rad` | `move forward` | `حرك للامام` / `اطلع لقدام` |
| `MOVE_BACKWARD` | `joint_2 += 0.25 rad` | `move backward` | `حرك للخلف` / `ارجع لورا` |
| `HOME` | `joint_1..3 = 0.0` | `home` | `ارجع للبداية` / `هوم` |
| `WAKE_UP` | MoveIt Task `0` (`0, 0, 0`, open `-0.7`) | `wake up` / `task 0` | `اصحى` / `استعد` / `تاسك 0` |
| `PICK_OBJECT` | MoveIt Task `1` (`-1.14, -0.6, -0.07`, close `0`) | `pick pen` / `task 1` | `امسك القلم` / `التقط القلم` / `تاسك 1` |
| `PLACE_OBJECT` | MoveIt Task `3` (`0.7, -0.45, -0.25`, open `-0.7`) | `place pen` / `task 3` | `سيب القلم` / `حط القلم` / `تاسك 3` |
| `SLEEP` | MoveIt Task `2` (`-1.57, 0.0, -0.9`, close `0`) | `sleep` / `task 2` | `نيم الذراع` / `وضع النوم` / `تاسك 2` |
| `STOP` | Cancel active goal + latch software E-Stop | `stop` | `توقف` / `ايقاف طارئ` / `قف` |

### What to Check in Gazebo Before Moving to Real Hardware

1. **Live 3D Sync:** Open the **3D Simulation** tab in the phone app (or `http://127.0.0.1:8000/app` in Chrome/Edge) and verify the 3D twin updates live as Gazebo moves.
2. **Task Execution Check (`joint_5` mimic):** Run `WAKE_UP`, `PICK_OBJECT`, `PLACE_OBJECT`, and `SLEEP`. Watch Terminal 1 logs to confirm `/task_server` executes cleanly (note `arm_moveit/config/moveit_controllers.yaml` lists `[joint_4, joint_5]` while `arm_controllers.yaml` lists `[joint_4]`; if `/task_server` aborts on `joint_5`, `ros2_voice_bridge.py` falls back to direct `arm_controller` + `gripper_controller`, and you may want to align `moveit_controllers.yaml` before hardware tests).
3. **E-Stop & Reset:** Tap **EMERGENCY STOP** during or after a command → verify motion stops and further commands are blocked (`EMERGENCY_STOP_ACTIVE`) → tap **Reset E-Stop** (`POST /robot/estop/reset`) → verify normal commands resume.

---

## 5. Stage 2 — Supervised Real Hardware Test (Arduino + Servos)

Only proceed after Stage 1 passes cleanly in Gazebo.

### Pre-Power Safety Checklist

1. **Upload Arduino Firmware:** Flash `src/arm_firmware/firmware/robot_control/robot_control.ino` (`115200` baud, servo pins: Base `8`, Shoulder `9`, Elbow `10`, Gripper `11`).
2. **Expect Startup Pose on Reset:** When USB serial opens or Arduino boots, `setup()` immediately writes `Base=90°, Shoulder=90°, Elbow=90°, Gripper=0°`. Make sure the arm has physical clearance before plugging in USB or switching on servo power.
3. **External Power & Physical Cutoff:** Power servos from an external `5V–6V` DC supply with Common GND and a **physical cutoff switch within arm's reach**.
   - `ros2_voice_bridge.py` reports `physical_estop_verified: false` (software stop cancels ROS goals, it does not cut motor power).
   - `ArmInterface::read()` mirrors commanded servo positions open-loop (`position_states_ = position_commands_`), so ROS 2 cannot detect mechanical stalls or collisions.
4. **Serial Permissions:** Confirm `/dev/ttyACM0` exists (`ls -l /dev/ttyACM0`) and your user is in the `dialout` group (`sudo usermod -aG dialout $USER`, then re-login once).

### Launch Real Hardware Stack

- **Terminal 1:**
  ```bash
  source /opt/ros/humble/setup.bash
  source ~/arm_ws/install/setup.bash
  ros2 launch arm_bringup real_robot.launch.py
  ```
- **Terminal 2:**
  ```bash
  cd ~/arm_ws
  ./run_voice_app.sh
  ```
- **First Move:** Start with a small low-risk command (`OPEN_GRIPPER` or `MOVE_LEFT`) while keeping a hand near the physical power switch, then verify **EMERGENCY STOP** + **Reset E-Stop** before testing Tasks `0`–`3`.

---

## 6. Quick Troubleshooting

| Problem | Likely Cause | Fix |
|---|---|---|
| Phone says connection refused / timed out | Wrong IP, different Wi-Fi, `ufw` blocking port `8000`, or router client isolation | Check `hostname -I`, allow `sudo ufw allow 8000/tcp`, or connect laptop to phone's **Mobile Hotspot**. |
| `401 Unauthorized` / `INVALID_AUTH_TOKEN` | Token in phone Settings doesn't match `.env.hardware` | Copy exact `API_AUTH_TOKEN` from `voice_robot_arm/.env.hardware` (no extra spaces/quotes) and save again. |
| `503 ROBOT_DISCONNECTED` | ROS 2 stack not running yet, or `/joint_states` / controllers not active | Confirm Terminal 1 (`simulated_robot.launch.py` or `real_robot.launch.py`) is running and `/arm_controller` + `/gripper_controller` are active. |
| `502 BRIDGE_AUTH_FAILED` | `EXTERNAL_ROBOT_TOKEN` mismatch between FastAPI and `ros2_voice_bridge.py` | Ensure `ros2_voice_bridge.py` was started **after** `.env.hardware` was generated (restart Terminal 1 if `.env.hardware` was just created on the first `./run_voice_app.sh` run). |
| Phone voice recognition doesn't understand Egyptian Arabic | Device missing Google Arabic speech pack or noisy mic | Switch language selector (`العربية` / `EN`), or type the command directly in the manual text box and tap **Interpret & Validate**. |
| 3D Viewer stays blank on phone | Using a release APK over HTTP, or phone cannot reach `:8000` | Use the **Debug APK** (`app-debug.apk`), confirm `http://<UBUNTU_IP>:8000/visualizer` opens in the phone's Chrome browser, then tap **Reload 3D**. |
