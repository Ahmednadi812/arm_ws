# Hardware / Robot-Control Team Integration Requirements

This document records verified findings from inspecting `https://github.com/Ahmednadi812/arm_ws` and lists every remaining specification Ahmed (the robotics/hardware team) must provide before replacing `ExternalRobotStubAdapter` with a verified real-robot `RobotAdapter`.

**Zero unverified ROS 2 topics, actions, serial packets, or hardware limits are implemented in this project.**

---

## 1. Verified Findings from `Ahmednadi812/arm_ws`

| Item | Verified in Repository | Notes / Discrepancies vs. README |
|---|---|---|
| **Robot Model (`arm.urdf.xacro`)** | 5 revolute joints (`joint_1`–`joint_5`) + fixed `virtual_joint`, `horizontal_arm_to_claw_support`, `rgb_camera_joint` | `joint_1` (Z), `joint_2` (X), `joint_3` (X) limited to `[-π/2, +π/2]`; `joint_4` (Z) `[-π/2, 0.0]`; `joint_5` (Z) `[0.0, +π/2]` mimics `joint_4` (`multiplier = -1`) |
| **Controllers (`arm_controllers.yaml`)** | `arm_controller` (`joint_1..3`), `gripper_controller` (`joint_4`), `joint_state_broadcaster` (`10 Hz`, position interfaces) | `moveit_controllers.yaml` lists `[joint_4, joint_5]` for `gripper_controller`, while `arm_controllers.yaml` and `slider_control.py` only command `[joint_4]` |
| **Hardware Interface (`armInterface`)** | Referenced in `arm_ros2_control.xacro` (`<plugin>arm_controller/armInterface</plugin>`, `/dev/ttyACM0`) when `is_sim:=false` | **MISSING:** No C++ `armInterface` plugin source, serial driver, or Arduino firmware exists in `arm_ws` |
| **MoveIt 2 (`arm_moveit`)** | Groups `arm` and `gripper`, KDL `position_only_ik: True`, velocity/accel scaling `0.1`, `home` group state (`0, 0, 0, 0`) | `initial_positions.yaml` omits `joint_5` |
| **License & Meshes** | 14 STL mesh files in `src/arm_description/meshes/` | **No `LICENSE` file** in repo (`package.xml` states `TODO: License declaration`), even though `README.md` displays an MIT badge |

---

## 2. Required Specifications Before Hardware Integration Can Begin

Ahmed must provide and confirm:
1. **Verified Robot Description & Meshes License:** Confirm whether the URDF/STL meshes are cleared for distribution and match the physical hardware dimensions.
2. **Confirmed ROS 2 Distribution & Build Instructions:** Confirm exact target distro (Humble vs. Iron/Jazzy) and verified `colcon build` steps.
3. **MoveIt 2 / `ros2_control` Runtime Interface:** Confirm exact controller/action contract (`arm_controller` vs `move_group`) and resolve the `joint_5` controller mismatch.
4. **Hardware Interface & Serial Protocol:** Implement and document `arm_controller/armInterface` and the Arduino serial protocol (baud rate, framing, checksums, ack/error codes).
5. **High-Level Robot Bridge API:** Define the authenticated HTTP/WebSocket bridge on the robot host that maps our validated commands (`MOVE_LEFT`, `OPEN_GRIPPER`, etc., or final confirmed command catalog) to safe MoveIt/trajectory goals — **never expose raw ROS 2 DDS ports publicly**.
6. **Verified Joint Names, Motion Bounds & Gripper Calibration:** Confirm physical calibration offsets (open/closed angles for `joint_4`, safe joint ranges under load).
7. **Hardware Emergency Stop & Safety Guarantees:** Confirm independent physical/firmware emergency stop behavior, cutoff verification, and safe manual reset rules.
8. **Expected State Telemetry:** Confirm state feedback format (`/joint_states` / fault status / busy flags) to map into `RobotAdapter.get_status()`.

---

## 3. Activation Safeguards in Backend

- `ROBOT_ADAPTER_MODE=simulator` is the default.
- `ENABLE_HARDWARE_MODE=false` is an explicit safety flag in `.env`.
- `ExternalRobotStubAdapter` fails safely (`503 HARDWARE_ADAPTER_NOT_CONFIGURED`) until a verified adapter is implemented and tested.
