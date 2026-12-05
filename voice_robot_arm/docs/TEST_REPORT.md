# VoiceRobotArm Test Report (Software Simulation & Automated Suite)

## Summary

- **Python Backend, NLU, Simulator & WebSocket (`pytest`):** `20/20` passed (`0` failures)
- **Live Uvicorn, Three.js Visualizer & WebSocket Smoke Check:** Passed (`GET /health`, `GET /visualizer?embedded=1`, `GET /static/sim_viewer/three.min.js`, authenticated `WS /ws/simulator` initial `state_snapshot`, `ping`/`pong`, and live `MOVE_LEFT` broadcast)
- **Flutter Static Analysis (`flutter analyze`):** Passed (`No issues found!`)
- **Flutter Unit & Widget Tests (`flutter test`):** `15/15` passed (`0` failures; mocked speech/HTTP/WebSocket + injectable WebView builder)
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
| `tests/test_commands_and_validation.py` | 4 | Passed | Provisional catalog (`GET /commands`), valid command execution, `422` rejection of unknown/malformed commands, idempotency replay & `409` conflict |
| `tests/test_simulator_faults_and_estop.py` | 4 | Passed | Disconnect (`503`), failure injection & recovery, timeout (`504`), E-Stop latch/reset, async E-Stop preemption |
| `tests/test_external_adapter_stub.py` | 1 | Passed | `ROBOT_ADAPTER_MODE=external` disables `/simulator/*` and returns `503 HARDWARE_ADAPTER_NOT_CONFIGURED` |
| `tests/test_logging_redaction.py` | 1 | Passed | `SensitiveDataFilter` redacts Bearer tokens in logs |
| `tests/test_voice_interpretation_and_validation.py` | 3 | Passed | `POST /command/interpret` (EN & Egyptian Arabic `ar_EG` without mutating simulator), rejection of ambiguous/negated/unsupported/incomplete phrases, `POST /command/validate` allowlist enforcement without execution |
| `tests/test_websocket_and_visualizer.py` | 4 | Passed | `GET /visualizer` + offline Three.js assets (`three.min.js`, `OrbitControls.js`), unauthenticated WebSocket rejection, authenticated `WS /ws/simulator` initial `state_snapshot` + `ping`/`pong` + live `MOVE_LEFT` broadcast, URDF joint limit clamping |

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
| `test/robot_api_client_test.dart` | 1 | Passed | UTF-8 Arabic decoding, Bearer header, `/command/interpret`, `/command/validate`, `/command` |
| `test/voice_command_interpreter_test.dart` | 3 | Passed | English phrases, Egyptian & MSA Arabic normalization, rejection of ambiguous, negated, numeric, and incomplete phrases |
| `test/voice_control_controller_test.dart` | 5 | Passed | Denied & permanently denied microphone permission, unavailable speech service & unsupported language, partial transcript streaming + confirmation gate + duplicate submission guard, simulation WebSocket state sync & mid-execution connection loss handling, clean cancellation |
| `test/widget_test.dart` | 6 | Passed | Simulation banner visibility, EN/AR toggle, confirmation gate before execution, ambiguous phrase feedback & editable transcript, live partial transcript & cancellation, embedded Simulation screen rendering/joint states/camera reset/error recovery, emergency stop button |

---

## 3. Manual Phone & Local Network Testing Steps

1. Create `.env` from `.env.example` in `voice_robot_arm/` and set a private `API_AUTH_TOKEN` while keeping `ROBOT_ADAPTER_MODE=simulator` and `ENABLE_HARDWARE_MODE=false`.
2. Start the backend on LAN (`uvicorn app.main:app --host 0.0.0.0 --port 8000`) or USB (`--host 127.0.0.1 --port 8000` with `adb reverse tcp:8000 tcp:8000`).
3. Build and install the debug APK (`flutter build apk --debug`).
4. Enter laptop IP/host (`192.168.x.x` or `127.0.0.1`), port `8000`, and `API_AUTH_TOKEN` in app **Settings**, tap **Test Connection**, then verify voice commands, confirmation gate, embedded **3D Simulation**, and **Emergency Stop**.
