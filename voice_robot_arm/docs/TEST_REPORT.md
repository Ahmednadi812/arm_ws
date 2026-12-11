# VoiceRobotArm Test Report (Software Simulation & Automated Suite)

## Summary

- **Python Backend, NLU, Bridge, Simulator & WebSocket (`pytest`):** `57/57` passed (`0` failures)
- **Live Uvicorn, Web UI (`/app`), Three.js Visualizer & WebSocket Smoke Check:** Passed (`GET /health`, `GET /app`, `GET /visualizer?embedded=1`, `GET /static/sim_viewer/three.min.js`, authenticated `WS /ws/simulator` initial `state_snapshot`, `"امسك القلم"` -> `PICK_OBJECT` broadcast `joint_1=-1.14`, `/stop`, `/robot/estop/reset`)
- **Flutter Static Analysis (`flutter analyze`):** Passed (`No issues found!`)
- **Flutter Unit & Widget Tests (`flutter test`):** `18/18` passed (`0` failures; mocked speech/HTTP/WebSocket + injectable WebView builder)
- **Physical Android Phone & Real Hardware Integration:** Pending end-to-end verification on physical device/hardware. (`ROBOT_ADAPTER_MODE=simulator`, `ENABLE_HARDWARE_MODE=false` by default.)

---

## 1. Python Backend, NLU, Simulator & WebSocket Tests (`tests/`)

Run from `voice_robot_arm/`:

```powershell
.\.venv\Scripts\python.exe -m pytest -v
```

| Test File | Cases | Result | Scope Verified |
|---|---|---|---|
| `tests/test_health_and_auth.py` | 3 | Passed | `/health` simulation flags, `401` on missing/invalid tokens, `503` fail-closed when `API_AUTH_TOKEN` is empty |
| `tests/test_commands_and_validation.py` | 5 | Passed | Provisional catalog (`GET /commands`, all `14` commands incl. `WAKE_UP`/`PICK_OBJECT`/`PLACE_OBJECT`/`SLEEP`), simulator task execution & mimic constraints, `422` rejection of unknown/malformed commands, idempotency replay & `409` conflict |
| `tests/test_simulator_faults_and_estop.py` | 4 | Passed | Disconnect (`503`), failure injection & recovery, timeout (`504`), E-Stop latch/reset, async E-Stop preemption |
| `tests/test_external_adapter_stub.py` | 1 | Passed | `ROBOT_ADAPTER_MODE=external` without full gate disables `/simulator/*` and returns `503 HARDWARE_ADAPTER_NOT_CONFIGURED` |
| `tests/test_hardware_gate.py` | 6 | Passed | Strict `build_robot_adapter` gate (`simulator` default, `ENABLE_HARDWARE_MODE`, bridge URL/token checks, 20s hardware timeout) |
| `tests/test_external_adapter.py` | 15 | Passed | `ExternalRobotAdapter` HTTP bridge integration against mocked bridge (`status`, `command`, `stop`, `clear_estop`, error/423/404 mapping) |
| `tests/test_estop_reset.py` | 4 | Passed | `POST /robot/estop/reset` auth, simulator latch release preserving joints, and `501 ESTOP_RESET_UNSUPPORTED` on unconfigured stub |
| `tests/test_timeout_cancels.py` | 3 | Passed | Timeout cancellation sends `POST /stop` and reports `stop_confirmed` + `stop_message` in `504 COMMAND_TIMEOUT` |
| `tests/test_logging_redaction.py` | 6 | Passed | `SensitiveDataFilter` redacts Bearer, `EXTERNAL_ROBOT_TOKEN`, query tokens, and dict args in logs |
| `tests/test_voice_interpretation_and_validation.py` | 3 | Passed | `POST /command/interpret` (EN & Egyptian Arabic `ar_EG` without mutating simulator), rejection of ambiguous/negated/unsupported/incomplete phrases, `POST /command/validate` allowlist enforcement without execution |
| `tests/test_websocket_and_visualizer.py` | 5 | Passed | `GET /visualizer`, `GET /app`, offline Three.js assets (`three.min.js`, `OrbitControls.js`), mode badges, unauthenticated WebSocket rejection, authenticated `WS /ws/simulator` live simulator & mocked `ExternalRobotAdapter` telemetry sync, URDF joint limit clamping |

---

## 2. Flutter Static Analysis, Unit & Widget Tests (`flutter_app/`)

Run from `voice_robot_arm/flutter_app/`:

```powershell
flutter pub get
flutter analyze --suppress-analytics
flutter test -r expanded --suppress-analytics
```

| Test File | Cases | Result | Scope Verified |
|---|---|---|---|
| `test/robot_api_client_test.dart` | 2 | Passed | UTF-8 Arabic decoding, Bearer header, `/command/interpret`, `/command/validate`, `/command`, `/robot/estop/reset`, `commandTimeout >= 60s` alignment, `504` `stop_confirmed` details, and `code`/`detail` error parsing |
| `test/voice_command_interpreter_test.dart` | 3 | Passed | English phrases, Egyptian & MSA Arabic normalization, rejection of ambiguous, negated, numeric, and incomplete phrases |
| `test/voice_control_controller_test.dart` | 6 | Passed | Denied/permanent mic permissions, unavailable speech/unsupported language, partial transcript + confirmation gate + duplicate guard, WebSocket sync + connection loss, cancellation, `/robot/estop/reset` & timeout `stop_confirmed` handling |
| `test/widget_test.dart` | 7 | Passed | Simulation & `HARDWARE` mode banner separation, EN/AR toggle, confirmation gate, ambiguous phrase editing, live partial transcript & cancellation, embedded Simulation screen/joint states/camera reset/error recovery, Emergency Stop & hardware E-Stop reset |

---

## 3. Manual Phone & Local Network Testing Steps

1. Create `.env` from `.env.example` in `voice_robot_arm/` and set a private `API_AUTH_TOKEN` while keeping `ROBOT_ADAPTER_MODE=simulator` and `ENABLE_HARDWARE_MODE=false`.
2. Start the backend on LAN (`uvicorn app.main:app --host 0.0.0.0 --port 8000`) or USB (`--host 127.0.0.1 --port 8000` with `adb reverse tcp:8000 tcp:8000`).
3. Build and install the debug APK (`flutter build apk --debug`).
4. Enter laptop IP/host (`192.168.x.x` or `127.0.0.1`), port `8000`, and `API_AUTH_TOKEN` in app **Settings**, tap **Test Connection**, then verify voice commands, confirmation gate, embedded **3D Simulation**, and **Emergency Stop**.
