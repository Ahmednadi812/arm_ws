# Team Workflow — How Bassam & Ahmed Work Together

This guide sets clear boundaries so Bassam's app/backend work and Ahmed's ROS 2/hardware work integrate smoothly without overwriting each other's files or breaking working code.

---

## 1. Package & Area Ownership

| Component / Folder | Primary Owner | Secondary Reviewer | Notes |
|---|---|---|---|
| `flutter_app/` (Android app, speech, UI, embedded WebView) | **Bassam** | Ahmed (UX testing only) | Android-only; no ROS code in Flutter |
| `backend/` (FastAPI, Bearer auth, bilingual NLU, allowlist validator, `/ws/simulator`, `/visualizer`) | **Bassam** | Ahmed (bridge schema review) | Hardware adapter stays stubbed until Stage 7 |
| `simulator/` (5-DOF state simulator) | **Bassam** | Ahmed (URDF limit verification) | Never shipped onto the physical robot |
| `docs/` & `scripts/` (Owner manuals & helper scripts) | **Bassam** | Ahmed (reviews Sections 6–8) | Hardware docs updated as Ahmed confirms specs |
| `arm_ws/src/arm_description/` (URDF, Xacro, STL meshes, license) | **Ahmed** | Bassam (reads for 3D geometry/limits) | Single source of truth for kinematics |
| `arm_ws/src/arm_controller/` (`ros2_control`, `armInterface`, controllers) | **Ahmed** | Bassam | Owns joint controllers & serial driver |
| `arm_ws/src/arm_moveit/` (MoveIt 2 SRDF, limits, planners, RViz) | **Ahmed** | Bassam | Owns safe trajectory planning |
| Arduino Firmware & Hardware Wiring | **Ahmed** | Bassam (safety sign-off) | Independent physical E-Stop & calibration |

---

## 2. Rules to Prevent Overwrites & Breakage

1. **Separate Workspaces & Feature Branches:** Bassam works in the app/backend repository/branches; Ahmed works in `arm_ws`. Neither deletes or reorganizes the other's directories.
2. **No Silent Contract Changes:** If either side wants to rename a command (`MOVE_LEFT`), add parameters, change a joint limit, or adjust status JSON fields, both must agree **before** editing code.
3. **Never Commit Secrets:** Never commit `.env`, API Bearer tokens, Android `key.properties`, or `.keystore`/`.jks` files.
4. **Always Keep Simulation Working:** Any future hardware adapter (`ExternalRobotAdapter`) must live cleanly alongside `SimulatorRobotAdapter` behind `RobotAdapter`; `simulator` remains the safe default.
5. **Pre-Merge Test Rule:**
   - Before Bassam pushes backend/app changes: `pytest -v`, `flutter analyze`, `flutter test`.
   - Before Ahmed releases `arm_ws` changes: `colcon build`, controller/URDF validation, and Stage 1–6 checklist verification.

---

## 3. Versioning the Interface & Maintaining Backward Compatibility

When Ahmed defines the ROS 2 Robot Bridge HTTP/WebSocket API:
- Include an explicit schema/contract version string (for example `api_version: "1.0.0"` or `/v1/...`).
- Treat existing fields in `RobotStatusResponse`, `CommandRecord`, and `JointStateInfo` as additive-only within a major version: add optional new fields rather than renaming `joint_1..joint_5`, `motion_state`, or `emergency_stopped`.
- Whenever a new command is added for real hardware, keep unsupported commands cleanly returning structured `422 UNKNOWN_COMMAND` or `503 HARDWARE_ADAPTER_NOT_CONFIGURED` rather than silently approximating motion.

---

## 4. Bug Reporting Format Between Bassam & Ahmed

When reporting a bug, always include:
1. **Component & Mode:** (Simulator vs. Mock Hardware vs. Physical Bridge)
2. **Commit / Build Version** and OS/device (e.g., `Ubuntu 22.04 ROS 2 Humble` or `Android 15 physical Android device`)
3. **Exact Steps to Reproduce**
4. **Expected vs. Actual Behavior** (with redacted logs—never include `API_AUTH_TOKEN`)

---

## 5. Return Checklist — What Ahmed Must Send Back to Bassam

Ahmed should copy, complete, and return this checklist before Stage 7 (`ExternalRobotAdapter`) begins:

- [ ] **Git Commit / Tag** of `arm_ws` containing all hardware fixes.
- [ ] **ROS 2 Distro & Ubuntu Version:** e.g. `Ubuntu __.__` + `ROS 2 ________`.
- [ ] **Resolved License:** `LICENSE` file committed and `package.xml` `<license>` tags updated (confirming whether 14 STL meshes can be bundled in Bassam's visualizer).
- [ ] **Final Verified Joint Table:** Confirmed names, axes, min/max radian limits, zero-angle pose, and `joint_5` mimic resolution across URDF, `arm.srdf`, `arm_controllers.yaml`, and `moveit_controllers.yaml`.
- [ ] **Confirmed Command Mapping Table:** For each of Bassam's 10 provisional commands (`MOVE_LEFT`, `MOVE_RIGHT`, `MOVE_UP`, `MOVE_DOWN`, `MOVE_FORWARD`, `MOVE_BACKWARD`, `OPEN_GRIPPER`, `CLOSE_GRIPPER`, `HOME`, `STOP`), confirm exact MoveIt/controller action or request any renamed/removed commands.
- [ ] **Bridge API Specification:** Confirmed URL scheme, authentication method, `/status` JSON fields (`joint_states`, `hardware_connected`, `physical_estop_verified`), `/command` submission payload/errors, and `/stop` behavior.
- [ ] **Safety Sign-Off:** Confirmed Stage 1–6 tests passed, physical hardware E-Stop tested independently, and serial/Wi-Fi disconnect fail-safe verified.
