# ROS 2 & Real Hardware Handoff Specification (For Ahmed)

This document is prepared for **Ahmed** (the robotics, ROS 2, MoveIt 2, `ros2_control`, Arduino firmware, and physical arm owner) based on live inspection of `https://github.com/Ahmednadi812/arm_ws` and our FastAPI adapter contract (`backend/app/adapters/base.py`).

> **Strict Rule:** Nothing on the FastAPI or Android side guesses ROS 2 topics, action names, MoveIt interfaces, or serial protocols. Real hardware mode remains disabled (`ENABLE_HARDWARE_MODE=false`) until the missing components below are completed, tested safely, and handed over.

---

## Responsibility Split

- **Bassam (Voice, App & Gateway Side):** Flutter Android application, runtime permissions, Android `speech_to_text`, deterministic bilingual EN/Arabic/Egyptian NLU, command allowlist validation, FastAPI REST/WebSocket backend, API Bearer authentication, software 5-DOF simulator, Three.js 3D visualizer, automated app/backend tests, and handover guides.
- **Ahmed (Robotics & Hardware Side):** ROS 2 workspace (`arm_ws`), URDF/Xacro & STL licensing, MoveIt 2 configuration, `ros2_control` setup, C++ hardware interface plugin (`armInterface` or verified replacement), Arduino firmware, physical E-Stop & wiring safety, and real-robot trajectory/bridge verification.

---

## 6.1 Live Inspection Findings From `Ahmednadi812/arm_ws`

**Inspected Repository State:** `main` branch, commit `b1b1077158c1` (`2026-11-29T17:20:37Z`, `57` files total).

### Verified Architecture Matches
1. **5-DOF Revolute Manipulator (`src/arm_description/urdf/arm.urdf.xacro`):**
   - `joint_1` (`base_link` → `base_plate`): origin `(0, 0, 0.307)`, axis `Z (0, 0, 1)`, range `[-π/2, +π/2]`
   - `joint_2` (`base_plate` → `forward_drive_arm`): origin `(-0.02, 0, 0.35)`, axis `X (1, 0, 0)`, range `[-π/2, +π/2]`
   - `joint_3` (`forward_drive_arm` → `horizontal_arm`): origin `(0, 0, 0.8)`, axis `X (1, 0, 0)`, range `[-π/2, +π/2]`
   - Fixed `horizontal_arm_to_claw_support`: origin `(0, 0.82, 0)`
   - `joint_4` (`claw_support` → `gripper_right`): origin `(-0.04, 0.13, -0.1)`, axis `Z (0, 0, 1)`, range `[-π/2, 0.0]`
   - `joint_5` (`claw_support` → `gripper_left`): origin `(-0.22, 0.13, -0.1)`, axis `Z (0, 0, 1)`, range `[0.0, +π/2]`, **`<mimic joint="joint_4" multiplier="-1"/>`**
   - Fixed `rgb_camera_joint`: origin `(0, 0.45, 0.2)`, `rpy="0 -0.5 1.57"`
2. **Controllers & MoveIt Configs Present:**
   - `arm_controllers.yaml` defines `joint_state_broadcaster` (`10 Hz`), `arm_controller`, and `gripper_controller`.
   - `arm_moveit/config/kinematics.yaml` uses `kdl_kinematics_plugin/KDLKinematicsPlugin` with `position_only_ik: True`.
   - `arm_moveit/config/joint_limits.yaml` downscales `default_velocity_scaling_factor: 0.1` and `default_acceleration_scaling_factor: 0.1`.

### Post-Merge Delivery Update (`feat/ros2-hardware-voice-integration`, `4d7ab13`..`97a9b69`)

Ahmed has since delivered the major ROS 2 & firmware components in `arm_ws`:
- **`LICENSE`** added at repository root (`MIT License`, Copyright 2026 Ahmed Nadi).
- **`src/arm_controller/src/arm_interface.cpp` & `arm_controller.xml`** implemented (`hardware_interface::SystemInterface` + `libserial` at `115200` baud sending `bXXX,sXXX,eXXX,gXXX,`; open-loop `read()` copies `position_commands_` to `position_states_`; controller `update_rate` raised to `100 Hz`).
- **`src/arm_firmware/firmware/robot_control/robot_control.ino`** implemented (Arduino `Servo` pins `8, 9, 10, 11` at `115200` baud) along with `arm_msgs`, `arm_moveit/config/moveit.rviz`, and `src/arm_bringup/` (`simulated_robot.launch.py`, `real_robot.launch.py`).
- **`src/arm_remote/` (`task_server.cpp` + `ros2_voice_bridge.py` + `alexa_interface.py`)** implemented, providing Tasks `0`–`3` (`WAKE_UP`, `PICK_OBJECT`, `SLEEP`, `PLACE_OBJECT`) and an authenticated HTTP bridge on port `8100` matching [BRIDGE_API.md](BRIDGE_API.md), plus `run_voice_app.sh` and `/app` Web Control Center.
- **Remaining Ubuntu / Hardware Verification Items:**
  1. Confirm in Gazebo / real ROS 2 runtime whether `arm_moveit/config/moveit_controllers.yaml` (`joints: [joint_4, joint_5]`) works cleanly alongside `arm_controllers.yaml` (`joints: [joint_4]`) when `/task_server` plans `gripper` trajectories (noting `ros2_voice_bridge.py` also includes a direct `["joint_4"]` `/gripper_controller` fallback).
  2. Keep hardware power supervision + independent physical E-Stop power cutoff mandatory (`ros2_voice_bridge.py` honestly reports `physical_estop_verified: false` and `armInterface::read()` is open-loop).
  3. Match `EXTERNAL_ROBOT_TIMEOUT_SECONDS=60.0` / `HARDWARE_COMMAND_TIMEOUT_SECONDS=60.0` (used in `run_voice_app.sh` and `ros2_voice_bridge.py`'s 55s MoveIt wait) with Flutter's `BackendDefaults.commandExecutionTimeout` (`65s`).

---

### Initial Baseline Gaps Previously Audited (`b1b1077`, Before `feat/ros2-hardware-voice-integration`)

1. **`joint_5` Controller & Config Inconsistencies:**
   - `moveit_controllers.yaml` lists **`joints: [joint_4, joint_5]`** under `gripper_controller`.
   - Meanwhile `arm_controllers.yaml` and `slider_control.py` command **only `["joint_4"]`**.
   - `arm_ros2_control.xacro` defines `<joint name="joint_5">` (mimic of `joint_4`, no `state_interface`) **only inside `<xacro:if value="$(arg is_sim)">`**, omitting it under `<xacro:unless value="$(arg is_sim)">` for real hardware.
   - `initial_positions.yaml` omits `joint_5` (`joint_1`–`joint_4` only).
   - `arm.srdf` places `joint_4` and `joint_5` inside `<group name="gripper">`, sets only `joint_4 = 0` in `<group_state name="home">`, and comments out `<!-- <passive_joint name="joint_5"/> -->`.
   - **Rule:** If `joint_5` is physically mechanically coupled/mimicked from `joint_4`, do **not** assume it has an independent motor or send independent controller targets unless the hardware actually drives two independent servos. Align `arm.srdf`, `arm_ros2_control.xacro`, `arm_controllers.yaml`, and `moveit_controllers.yaml` cleanly.
2. **Missing `arm_controller/armInterface` Hardware Plugin:**
   - `arm_ros2_control.xacro` (`is_sim:=false`) references `<plugin>arm_controller/armInterface</plugin>` with `<param name="port">/dev/ttyACM0</param>`, **however `arm_ws` contains zero C++ source files (`.cpp`/`.hpp`), zero `pluginlib` XML exports, and `src/arm_controller/CMakeLists.txt` compiles no libraries**.
3. **Missing Arduino Firmware:**
   - No `.ino`, PlatformIO, serial protocol doc, pin mapping, or wiring diagram exists in `arm_ws`.
4. **Python Script & Launch Packaging Gaps:**
   - `src/arm_controller/CMakeLists.txt` only installs `launch` and `config`; it does **not** install `arm_controller/slider_control.py` (no `ament_cmake_python` or `install(PROGRAMS ...)`).
   - `src/arm_moveit/launch/moveit.launch.py` passes `config/moveit.rviz`, which is **missing** from `src/arm_moveit/config/`.
   - `src/arm_description/package.xml` supports conditional `ign_ros2_control` (Humble) vs `gz_ros2_control` (Iron+), yet `arm_ros2_control.xacro` hardcodes `ign_ros2_control/IgnitionSystem` when `is_sim:=true`.
5. **Unresolved License Declaration:**
   - `README.md` shows an MIT badge and links `LICENSE`, yet **no `LICENSE` file exists** in the repo (`license: None` on GitHub API) and all three `package.xml` files still say `<license>TODO: License declaration</license>`. (Also `src/arm_description/meshes/` contains duplicated zip archives `3. arduinobot_meshes.zip.zip` alongside the 14 STL files.)

---

## 6.2 Concrete Checklist for Ahmed

### A. Robot Description (`arm_description`)
- [ ] Confirm final URDF/Xacro dimensions (`0.01` STL scaling, offsets, link hierarchy) match the physical arm.
- [ ] Verify all 14 STL meshes and add an explicit `LICENSE` file plus valid `<license>` tags in every `package.xml`.
- [ ] Verify joint names (`joint_1..joint_5`), axes, origins, radian limits, and zero-angle sign conventions.
- [ ] Decide cleanly how mimic `joint_5` behaves (`passive_joint` / URDF mimic vs. dual servo) and remove contradictions across `arm_controllers.yaml`, `moveit_controllers.yaml`, and `arm_ros2_control.xacro`.

### B. ROS 2 Environment
- [ ] Confirm exact Ubuntu version (`22.04` vs `24.04`) and exact ROS 2 distribution (`Humble` vs `Iron`/`Jazzy`) matching `package.xml` conditions (`ign_ros2_control` vs `gz_ros2_control`).
- [ ] Document exact `rosdep install` and `colcon build` commands and fix `arm_controller/CMakeLists.txt` if `slider_control.py` is used.
- [ ] Document workspace sourcing (`source install/setup.bash`) and exact verified launch commands for `arm_description`, `arm_moveit`, and `arm_controller`.

### C. MoveIt 2 (`arm_moveit`)
- [ ] Verify `arm.srdf` groups (`arm`, `gripper`), end-effector configuration, `home` state, collision matrix, and whether `joint_5` is `<passive_joint>`.
- [ ] Verify `kinematics.yaml`, `joint_limits.yaml`, planning pipeline, and `moveit_controllers.yaml`.
- [ ] Add or remove the missing `config/moveit.rviz` referenced in `moveit.launch.py`.
- [ ] Verify planning and trajectory execution cleanly in RViz **before** connecting motors.

### D. `ros2_control` (`arm_controller`)
- [ ] Verify `<ros2_control name="RobotSystem">` hardware definitions for both sim and real hardware (`is_sim:=false`).
- [ ] Confirm command and state interfaces (`position`), `controller_manager` `update_rate`, `joint_state_broadcaster`, and `JointTrajectoryController` joint lists.
- [ ] Test controller load, configure, activate, and deactivate lifecycle transitions cleanly.

### E. Hardware Interface (`armInterface`)
- [ ] Implement (or identify the real repo containing) the missing C++ `arm_controller/armInterface` `hardware_interface::SystemInterface` plugin + `pluginlib` XML + `CMakeLists.txt`/`package.xml` exports.
- [ ] Document serial device handling (e.g., `/dev/ttyACM0`, udev/permissions), baud rate, framing/packet format, checksums, and read/write rates.
- [ ] Document how joint positions are read back (real encoders vs. open-loop echoed targets) and how serial disconnects, malformed frames, and lifecycle errors (`on_activate`, `on_deactivate`, `on_error`) are handled safely.

### F. Arduino Firmware
- [ ] Document microcontroller board model, servo/motor models, motor drivers, sensors/encoders (if any), and full pinout table.
- [ ] Document power supply voltage/current, common ground, and external motor power cutoff.
- [ ] Document the exact serial command & feedback protocol (must match `armInterface` byte-for-byte), calibration offsets/home angles, hardware mechanical end-stops, and microcontroller E-Stop behavior.

### G. Physical Safety (Mandatory Before First Power-On Movement)
- [ ] Verify mechanical travel bounds match URDF limits before attaching full load.
- [ ] Verify electrical limits, fuse/power switch placement, and single-axis direction checks.
- [ ] Wire and test an **independent physical hardware Emergency Stop** (cuts motor power directly or latches firmware immediately—never treat a Flutter button as a certified physical E-Stop).
- [ ] Verify safe startup pose, safe shutdown/hold behavior, serial disconnect fail-safe, and **zero uncommanded jump** when USB/Wi-Fi/app reconnects.

---

## 6.3 Required ROS 2 Simulation Proof Before Real Hardware

Before wiring motors to ROS 2, Ahmed must demonstrate in ROS 2 simulation / mock hardware:
1. URDF/Xacro expands and loads cleanly with zero warnings/errors.
2. Full STL robot model renders properly in RViz.
3. `/joint_states` publishes consistent `joint_1..joint_5` values at expected rate.
4. MoveIt 2 plans collision-free trajectories cleanly inside RViz.
5. `controller_manager` spawns `joint_state_broadcaster`, `arm_controller`, and `gripper_controller` cleanly.
6. ROS mock hardware (`mock_components/GenericSystem` or Gazebo) executes a planned trajectory end-to-end.
7. `/joint_states` feedback reflects the executed trajectory accurately.

*(Passing RViz/mock-hardware tests does **not** verify electrical power, motor direction, stall current, or hardware E-Stop!)*

---

## 6.4 Future Hardware Integration Contract (With FastAPI `RobotAdapter`)

Our backend (`backend/app/adapters/base.py`, `external_stub_adapter.py`, and `external_adapter.py`) isolates all execution behind `RobotAdapter`:
- `health_check()` → adapter name, `execution_mode`, `connected`
- `get_status()` → `RobotStatusResponse`
- `send_command(command_id, ValidatedCommand)` → `CommandRecord`
- `stop(reason, request_id)` → `StopResponse`
- `clear_estop()` → `RobotStatusResponse` (mapped to `POST /robot/estop/reset`)
- `get_command_result(command_id)` → `CommandRecord | None`

### Bridge Contract Ready for Ahmed's Server (`docs/BRIDGE_API.md`)

Rather than forcing Windows FastAPI to talk raw ROS 2 DDS over Wi-Fi (fragile across subnets/firewalls and unsupported natively here), `backend/app/adapters/external_adapter.py` implements an authenticated HTTP client against the ROS 2 Robot Bridge contract documented in [BRIDGE_API.md](BRIDGE_API.md):
- FastAPI (`ExternalRobotAdapter`) calls Ahmed's authenticated HTTP bridge (`/health`, `/status`, `/command`, `/stop`, `/estop/reset`, `/commands/{id}`) over local trusted LAN/TLS using `EXTERNAL_ROBOT_TOKEN`.
- Inside Ahmed's ROS 2 computer, Ahmed implements that bridge server wrapping verified MoveIt 2 / `ros2_control` goals. If Ahmed's existing ROS 2 bridge uses slightly different paths or payloads, share the exact contract so Bassam can re-point `ExternalRobotAdapter`.

### Contract Capabilities Ahmed's Bridge Must Support (No ROS Names Assumed)

1. **Connection & Readiness:** Authenticated health endpoint reporting whether ROS 2 controllers and Arduino serial link are both active (`hardware_connected`).
2. **Joint State Telemetry:** Live positions (`rad`), min/max bounds, gripper state, and controller motion state (`IDLE`, `EXECUTING`, `STOPPED`, `ERROR`, `DISCONNECTED`).
3. **High-Level Command Submission:** Accept an allowlisted command ID + `command_id` / `request_id` idempotency key; reject invalid/busy states without queueing unsafe surprises.
4. **Execution Outcome & Rejection:** Synchronous/asynchronous status reporting `COMPLETED`, `REJECTED`, `FAILED`, `STOPPED`, or `TIMED_OUT` with clear error codes.
5. **Hardware Faults & Disconnects:** Explicit fault codes for serial unplug, firmware timeout, over-limit, or controller inactive.
6. **Hardware E-Stop State (`physical_estop_verified`):** Report hardware E-Stop state accurately and implement high-priority motion halt + manual physical reset guarantee.

---

## 6.5 Nine-Stage Hardware Integration Plan (Never Skip Stages)

1. **Stage 1 — Static URDF/Xacro & Config Validation:** Resolve `joint_5` mimic, STL licensing, `CMakeLists.txt`, and `moveit.rviz`.
2. **Stage 2 — RViz & MoveIt Planning:** Plan trajectories visually with zero controllers connected.
3. **Stage 3 — ROS Mock-Hardware / Gazebo Execution:** Confirm `FollowJointTrajectory`, controllers, and `/joint_states` loop.
4. **Stage 4 — Hardware Interface Link (Motors Unpowered / Safe Bench):** Load `armInterface` and confirm serial handshake without enabling actuator power.
5. **Stage 5 — Read-Only Hardware Telemetry:** Manually move/verify sensors or confirm Arduino state echo reads cleanly into ROS 2 without motion commands.
6. **Stage 6 — Low-Risk Single-Axis Motion Under Direct Supervision:** Test small 5°–10° movements on one joint at low velocity (`0.1`) with physical E-Stop in hand.
7. **Stage 7 — FastAPI Bridge Verification (Mock-Verified, Ready for Real Server):** Connect Bassam's gated `ExternalRobotAdapter` to Ahmed's authenticated ROS 2 bridge matching [BRIDGE_API.md](BRIDGE_API.md) and test via PowerShell/pytest first (mobile app off).
8. **Stage 8 — Android App Integration (Simulation Mode Verification First):** Test Settings, command confirmation gate, E-Stop propagation, and live 3D joint feedback from real hardware telemetry.
9. **Stage 9 — Full End-to-End Supervised System Test:** Run bilingual voice → confirm → physical motion → WebSocket telemetry → E-Stop under full supervision.
