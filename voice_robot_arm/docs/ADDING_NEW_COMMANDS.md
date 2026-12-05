# How to Add New Voice Commands Safely

This guide explains where command definitions, English/Arabic/Egyptian phrases, backend validation, simulator motion, Android preview rules, tests, and documentation live so you can extend **VoiceRobotArm** yourself cleanly.

---

## 1. Where Every Layer Lives

| Step | Layer | File Path | Role |
|---|---|---|---|
| 1 | Command ID enum | `backend/app/models/commands.py` (`ProvisionalCommandName`) | Authoritative list of valid command IDs on the server. |
| 2 | Backend validation catalog | `backend/app/validation/validator.py` (`PROVISIONAL_COMMAND_CATALOG`) | Describes each allowlisted command returned by `GET /commands` and enforced by `CommandAllowlistValidator`. |
| 3 | Backend NLU phrases (EN + MSA + Egyptian Arabic) | `backend/app/nlu/interpreter.py` (`_COMMAND_PHRASES`) | Maps normalized speech/text to exact `ProvisionalCommandName` IDs. |
| 4 | Python simulator motion & joints | `simulator/engine.py` (`_apply_motion` and helper functions) | Updates `joint_1..joint_5`, `gripper_state`, and `(x, y, z)` within URDF limits (`simulator/models.py`). |
| 5 | Client fallback allowlist & phrase preview | `flutter_app/lib/src/features/voice_control/domain/voice_command_interpreter.dart` (`defaultAllowlist`, `_commandPhrases`) | Fast client-side check matching backend rules before calling `POST /command/interpret`. |
| 6 | Android UI | `flutter_app/lib/src/features/voice_control/...` | **Usually needs NO edits** because `supportedCommands` comes dynamically from `GET /commands` and `joint_states` renders dynamically. Only custom dedicated buttons require UI edits. |
| 7 | Automated tests | `tests/test_voice_interpretation_and_validation.py`, `tests/test_commands_and_validation.py`, `flutter_app/test/voice_command_interpreter_test.dart` | Verifies positive matches, rejection rules, simulator bounds, and client/backend agreement. |
| 8 | Documentation | `docs/COMMAND_REFERENCE.md` | Keeps the supported phrase reference accurate. |

---

## 2. Case A vs. Case B — Know Which One You Are Doing

### Case A — Adding Another Phrase for an Existing Command

**Example:** Adding `"حود شمال شويه"` as another Egyptian Arabic phrase for the already-supported `MOVE_LEFT` command.

- **What changes:**
  1. Add the phrase to `ProvisionalCommandName.MOVE_LEFT` in `backend/app/nlu/interpreter.py` (`_COMMAND_PHRASES`).
  2. Add the same phrase to `'MOVE_LEFT'` in `flutter_app/lib/src/features/voice_control/domain/voice_command_interpreter.dart` (`_commandPhrases`).
  3. Add unit test assertions in `tests/test_voice_interpretation_and_validation.py` and `flutter_app/test/voice_command_interpreter_test.dart`.
  4. Update `docs/COMMAND_REFERENCE.md`.
- **What does NOT change:** Backend enum, `CommandAllowlistValidator`, `simulator/engine.py`, REST schemas, WebSocket sync, Android UI layout, or Ahmed's ROS 2 interface!
- **Need to rebuild APK?** Yes—because the Android app also embeds `_commandPhrases` inside `VoiceCommandInterpreter` for fast pre-check before hitting the server.

### Case B — Adding a Brand-New Command Identifier

**Example:** Introducing a brand-new operation such as `CENTER_BASE` or `HALF_OPEN_GRIPPER`.

- **Why this impacts more layers:**
  1. **Backend Enum & Validator:** Must be added to `ProvisionalCommandName` (`backend/app/models/commands.py`) and `PROVISIONAL_COMMAND_CATALOG` (`backend/app/validation/validator.py`), otherwise `CommandAllowlistValidator` rejects it with `422 UNKNOWN_COMMAND`.
  2. **Simulator:** Must be added to `_apply_motion()` (`simulator/engine.py`), otherwise executing it raises `KeyError`.
  3. **Bilingual NLU:** Add EN, MSA Arabic, and Egyptian Arabic phrases in both `backend/app/nlu/interpreter.py` and `flutter_app/lib/src/features/voice_control/domain/voice_command_interpreter.dart` (plus add the command ID to `VoiceCommandInterpreter.defaultAllowlist`).
  4. **Android UI & APK:** Existing voice/text preview UI automatically works once `GET /commands` returns it, though offline unit tests expect the new command in `defaultAllowlist`, so rebuild the APK after updating `voice_command_interpreter.dart`.
  5. **Future ROS 2 Hardware Integration:** Every new command ID must also be agreed with **Ahmed** and implemented on the ROS 2 bridge before real hardware can run it.

---

## 3. Worked Example (Simulation Tutorial — Do Not Apply Unless Wanted)

Suppose you want to add a harmless simulator-only command called `CENTER_BASE` that centers only the rotating base (`joint_1 = 0.0`) without lowering or lifting `joint_2` / `joint_3`. Here is every exact edit you would make:

### Step 1 — Add Command ID (`backend/app/models/commands.py`)
In `class ProvisionalCommandName(str, Enum)`:
```python
    HOME = "HOME"
    CENTER_BASE = "CENTER_BASE"
    STOP = "STOP"
```

### Step 2 — Register in Allowlist Catalog (`backend/app/validation/validator.py`)
In `PROVISIONAL_COMMAND_CATALOG`:
```python
    CommandDescriptor(
        command=ProvisionalCommandName.CENTER_BASE,
        description_en="Provisional simulated command to center base joint_1 only.",
        description_ar="أمر تجريبي محاكاة لتوسيط القاعدة فقط.",
    ),
```

### Step 3 — Add EN, Arabic & Egyptian Phrases (`backend/app/nlu/interpreter.py`)
In `_COMMAND_PHRASES`:
```python
    ProvisionalCommandName.CENTER_BASE: (
        "center_base",
        "center base",
        "center arm",
        "توسيط القاعده",
        "وسط القاعده",
        "عدّل القاعده",
        "خلي القاعده في النص",
    ),
```
*(Remember how `normalize_phrase` works: always check normalized forms without diacritics; `أ/إ/آ` become `ا`, `ة` becomes `ه`, and `ى` becomes `ي`.)*

### Step 4 — Implement Simulator Action (`simulator/engine.py`)
Add `_center_base` and register it in `_apply_motion`:
```python
def _center_base(state: SimulatorState) -> str:
    state.x = 0.0
    state.joints.joint_1 = 0.0
    return "Simulated base centered (joint_1 = 0 rad)."
```
Inside `_apply_motion`:
```python
        ProvisionalCommandName.HOME: _go_home,
        ProvisionalCommandName.CENTER_BASE: _center_base,
```
*(Keep `joint_1` strictly within `[-HALF_PI, HALF_PI]`; `0.0` is safely centered inside `arm.urdf.xacro` bounds.)*

### Step 5 — Mirror in Flutter Client Interpreter (`flutter_app/lib/src/features/voice_control/domain/voice_command_interpreter.dart`)
1. Add `'CENTER_BASE'` to `defaultAllowlist`.
2. Add the same phrases under `'CENTER_BASE'` in `_commandPhrases`:
```dart
    'CENTER_BASE': [
      'center base',
      'center arm',
      'توسيط القاعده',
      'وسط القاعده',
      'عدل القاعده',
      'خلي القاعده في النص',
    ],
```

### Step 6 — Add Tests & Update Docs
1. In `tests/test_voice_interpretation_and_validation.py`, assert `"center base"` and `"خلي القاعده في النص"` return `VALID` + `CENTER_BASE` and `"CENTER_BASE"` updates `joint_1 == 0.0`.
2. In `flutter_app/test/voice_command_interpreter_test.dart`, assert the English and Egyptian phrases map to `'CENTER_BASE'`.
3. Add `CENTER_BASE` to `docs/COMMAND_REFERENCE.md`.

### Step 7 — Verify Everything & Rebuild Android APK
```powershell
Set-Location voice_robot_arm
.\backend\.venv\Scripts\python.exe -m pytest -v

Set-Location voice_robot_arm\flutter_app
flutter analyze --suppress-analytics
flutter test --suppress-analytics
flutter build apk --debug --suppress-analytics
```

### Common Mistakes & How to Avoid Them
- **Subphrase collisions:** Avoid single-word phrases that appear inside existing phrases (for example, adding `"base"` alone could match `"reset base"` or collide with two commands → triggering `AMBIGUOUS`).
- **Adding phrases only in Flutter or only in Backend:** Both `interpreter.py` AND `voice_command_interpreter.dart` must agree, otherwise client preview rejects it before calling `POST /command/interpret`, or backend rejects it after preview.
- **Forgetting Arabic normalization (`أ/ة/ى`):** Always write normalized letters without `أ`/`إ`/`آ`, `ة`, `ى`, or diacritics—or keep the exact spelling handled by `normalize_phrase()` / `VoiceCommandInterpreter.normalize()`.

### Rollback Instructions
If a new command breaks tests or behaves unexpectedly, remove the entries added across those 5 files (`commands.py`, `validator.py`, `interpreter.py`, `engine.py`, `voice_command_interpreter.dart`) and their test lines, then re-run `pytest -v`, `flutter analyze`, and `flutter test` until everything returns green.

---

## 4. Command Safety Rules (Never Bypass These)

1. **Why Commands Must Be Allowlisted:** Allowing arbitrary text directly to controllers invites injection, typos, and unpredictable motion. Only fixed symbols in `ProvisionalCommandName` can reach an adapter.
2. **Why Arbitrary Angles Cannot Be Accepted:** Saying `"rotate 90 degrees"` or passing JSON `parameters={"angle": 90}` is rejected (`UNSUPPORTED` / `422 DISALLOWED_PARAMETERS`) until physical calibration, collision zones, and signed trajectory validation exist with MoveIt 2.
3. **How Joint Limits Are Enforced:** `simulator/engine.py` clamps every step inside verified URDF bounds (`[-π/2, +π/2]` for `joint_1..3`, `[-π/2, 0.0]` for `joint_4`, `joint_5 = -joint_4`), reporting when a joint hits a limit.
4. **How Ambiguous Commands Are Rejected:** If a phrase contains negation (`لا`, `مش`, `not`), conflicting pairs (`left` + `right`, `افتح` + `اقفل`), or matches more than one command, both interpreters reject it without sending anything.
5. **Why Speech Transcript != Valid Command:** Live partial words during recognition never call `/command/validate` or `/command`. Even after final recognition + `/command/interpret` + `/command/validate`, **zero** movement occurs until you explicitly press **Confirm & Execute** (`AWAITING_CONFIRMATION` gate).
