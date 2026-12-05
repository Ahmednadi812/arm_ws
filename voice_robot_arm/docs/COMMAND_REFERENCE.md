# Beginner-Friendly Command Reference

> **Important Status Notice:** All `10` commands below are **provisional (`provisional: true`)** for **Software Simulation Only**. They control `LightweightRobotSimulator` (`simulator/`) inside your laptop and update the 3D viewer. **None of them are connected to real physical robot hardware yet.**

Every command must be accepted **both** by the deterministic interpreter (`backend/app/nlu/interpreter.py` and `flutter_app/lib/src/features/voice_control/domain/voice_command_interpreter.dart`) and the strict allowlist validator (`backend/app/validation/validator.py`), followed by your explicit tap on **Confirm & Execute** (except Emergency Stop, which triggers `POST /stop` immediately).

---

## 1. Currently Supported Provisional Commands (`10` Total)

All phrases listed below are actually present in the current source code (matching works after lowercasing, removing Arabic diacritics, normalizing `أ/إ/آ → ا`, `ة → ه`, `ى → ي`, replacing `_` with space, and stripping punctuation).

| Command ID | Supported English Phrases | Supported Arabic Phrases (MSA) | Egyptian Arabic (`ar_EG`) Examples | What It Does in Simulator | Affects Simulator? | Safe for Software-Only Testing? | Required Before Physical Hardware |
|---|---|---|---|---|---|---|---|
| `MOVE_LEFT` *(Provisional)* | `move_left`, `move left`, `move arm left`, `move the arm left`, `move the arm to the left`, `move to the left`, `go left`, `shift left`, `turn left`, `left` | `حرك الذراع لليسار`, `حرك الذراع يسار`, `حرك لليسار`, `حرك يسار`, `اتجه لليسار`, `لليسار`, `يسار` | `حرك شمال`, `لف شمال`, `روح شمال`, `حود شمال`, `وديه شمال`, `شمال` | Steps `joint_1` (`Z` axis) by `+0.35 rad`, clamped to `[-π/2, +π/2]` (`±1.5708 rad`) and `x -= 0.25`. | Yes | Yes | Ahmed must verify `joint_1` positive direction, safe angular step, speed scaling, and physical clearance. |
| `MOVE_RIGHT` *(Provisional)* | `move_right`, `move right`, `move arm right`, `move the arm right`, `move the arm to the right`, `move to the right`, `go right`, `shift right`, `turn right`, `right` | `حرك الذراع لليمين`, `حرك الذراع يمين`, `حرك لليمين`, `حرك يمين`, `اتجه لليمين`, `لليمين`, `يمين` | `لف يمين`, `روح يمين`, `حود يمين`, `وديه يمين` | Steps `joint_1` (`Z` axis) by `-0.35 rad`, clamped to `[-π/2, +π/2]` and `x += 0.25`. | Yes | Yes | Ahmed must confirm direction sign, safe joint step, and MoveIt/controller execution path. |
| `MOVE_UP` *(Provisional)* | `move_up`, `move up`, `move arm up`, `move the arm up`, `go up`, `raise arm`, `raise the arm`, `lift up`, `up` | `حرك للاعلى`, `حرك اعلى` *(normalized)*, `ارفع الذراع`, `للاعلى` | `ارفع لفوق`, `اطلع لفوق`, `طلع لفوق`, `لفوق`, `فوق` | Steps `joint_3` (`X` axis) by `+0.25 rad`, clamped to `[-π/2, +π/2]` and `z += 0.25`. | Yes | Yes | Ahmed must confirm elbow/shoulder axis behavior, gravity payload limits, and collision bounds. |
| `MOVE_DOWN` *(Provisional)* | `move_down`, `move down`, `move arm down`, `move the arm down`, `go down`, `lower arm`, `lower the arm`, `down` | `حرك للاسفل`, `حرك اسفل`, `نزل الذراع`, `للاسفل` | `نزل لتحت`, `انزل لتحت`, `لتحت`, `تحت` | Steps `joint_3` (`X` axis) by `-0.25 rad`, clamped to `[-π/2, +π/2]` and `z -= 0.25`. | Yes | Yes | Ahmed must confirm safe downward workspace limit to prevent hitting table/mount. |
| `MOVE_FORWARD` *(Provisional)* | `move_forward`, `move forward`, `move arm forward`, `move the arm forward`, `go forward`, `push forward`, `forward` | `حرك للامام`, `حرك امام`, `للامام` | `اطلع لقدام`, `روح قدام`, `حرك قدام`, `لقدام`, `قدام` | Steps `joint_2` (`X` axis) by `-0.25 rad`, clamped to `[-π/2, +π/2]` and `y += 0.25`. | Yes | Yes | Ahmed must verify `joint_2` forward/backward sign convention vs. URDF `arm_ros2_control`. |
| `MOVE_BACKWARD` *(Provisional)* | `move_backward`, `move backward`, `move arm backward`, `move the arm backward`, `move back`, `go back`, `go backward`, `backward`, `back` | `حرك للخلف`, `رجع الذراع للخلف`, `رجع للخلف`, `ارجع للخلف`, `للخلف` | `ارجع لورا`, `رجع لورا`, `لورا`, `ورا` | Steps `joint_2` (`X` axis) by `+0.25 rad`, clamped to `[-π/2, +π/2]` and `y -= 0.25`. | Yes | Yes | Ahmed must verify physical backward limit and self-collision avoidance. |
| `OPEN_GRIPPER` *(Provisional)* | `open_gripper`, `open gripper`, `open the gripper`, `open hand`, `open the hand`, `release gripper`, `release` | `افتح الماسك`, `افتح القبضة` | `افتح الجريبر`, `افتح الكماشة`, `افتح الايد`, `افتح ايد الروبوت`, `فك الماسك`, `سيب` | Sets `gripper_state = OPEN`, `joint_4 = -1.05 rad`, and `joint_5 = +1.05 rad` (`mimic` `-joint_4`). | Yes | Yes | Ahmed must confirm real calibrated open angle, resolve `joint_5` controller mismatch, and verify servo stall protection. |
| `CLOSE_GRIPPER` *(Provisional)* | `close_gripper`, `close gripper`, `close the gripper`, `close hand`, `close the hand`, `grab`, `grip` | `اقفل الماسك`, `اغلق الماسك`, `اقفل القبضة`, `اغلق القبضة` | `اقفل الجريبر`, `اغلق الجريبر`, `اقفل الكماشة`, `اقفل الايد`, `امسك`, `اقبض` | Sets `gripper_state = CLOSED`, `joint_4 = 0.0 rad`, and `joint_5 = 0.0 rad`. | Yes | Yes | Ahmed must confirm real calibrated close angle, current/force limiting, and gripper firmware ack. |
| `HOME` *(Provisional)* | `home`, `go home`, `return home`, `return to home`, `reset position`, `home position` | `نقطة البداية`, `ارجع للبداية`, `وضع البداية`, `الوضع الاصلي`, `ارجع للوضع الاصلي` | `رجع للبداية`, `البيت`, `هوم` | Resets `joint_1..3` and simulated `(x, y, z)` to `0.0` (preserves gripper open/close state). | Yes | Yes | Ahmed must match physical `home` group state in `arm.srdf` and safe trajectory planning. |
| `STOP` *(Provisional)* | `stop`, `emergency stop`, `halt`, `abort`, `freeze` | `توقف`, `ايقاف طارئ`, `ايقاف`, `وقف الذراع`, `قف` | `وقف`, `اقف`, `استوب` | Preempts any in-flight simulated motion, sets `motion_state = STOPPED`, latches `emergency_stopped = true`. **Physical hardware E-Stop is `false` / NOT present.** | Yes | Yes *(Software simulation only)* | Ahmed must implement and independently certify hardware/firmware E-Stop cutoff and manual reset. |

---

## 2. Phrases Explicitly Rejected for Safety (`UNSUPPORTED` / `AMBIGUOUS` / `UNRECOGNIZED`)

The interpreter and validator intentionally refuse the following inputs so raw AI/voice text can never surprise a robot:

- **Any numbers, angles, or units:** Phrases containing digits (`0-9`, `٠-٩`), `degree`/`degrees`/`درجة`, `angle`/`زاوية`, `cm`/`mm`/`meter`/`سنتي`/`سم`/`ملي`/`متر`, `percent`/`بالمية`, `speed`/`velocity`/`سرعة` → rejected as `UNSUPPORTED`.
- **Direct hardware or joint terms:** `joint`/`مفصل`, `motor`/`موتور`/`محرك`, `pwm`, `gcode`, `ros`, `arduino`, `calibrate`/`معايرة` → rejected as `UNSUPPORTED`.
- **Unimplemented compound tasks:** `pick up`, `pickup`, `place`, `drop`, `wave`, `rotate`, `spin`, `دور`, `التقط`, `شيل`, `حط`, `نزل الكوباية` (note: backend rejects `نزل الكوباية` as `UNSUPPORTED`) → rejected.
- **Negations & cancellations:** `don't`, `not`, `never`, `cancel`, `undo`, `لا`, `مش`, `متحركش`, `ماتحركش`, `متفتحش`, `ماتفتحش`, `متقفلش`, `ماتقفلش`, `بلاش` → rejected as `AMBIGUOUS`.
- **Conflicting pairs in one sentence:** e.g. `"move left and right"`, `"افتح واقفل الماسك"`, `"فوق وتحت"`, `"قدام وورا"` → rejected as `AMBIGUOUS`.
- **Incomplete fragments alone:** `"move"`, `"arm"`, `"open"`, `"gripper"`, `"حرك"`, `"الماسك"`, `"افتح"` → rejected as `UNRECOGNIZED`.
- **Extra JSON `parameters`:** Sending `{"angle": 45}` in `POST /command` or `POST /command/validate` is always rejected by `CommandAllowlistValidator` with HTTP `422 DISALLOWED_PARAMETERS`.
