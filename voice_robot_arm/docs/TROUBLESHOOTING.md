# Troubleshooting Guide (Windows Host + Android Client)

## 1. `python` runs Inkscape Python instead of Python 3.11
- **Cause:** `C:\Program Files\Inkscape\bin\python.exe` appears ahead of user Python in `PATH`.
- **Fix:** Always invoke the backend virtual environment interpreter directly:
  ```powershell
  .\backend\.venv\Scripts\python.exe -m uvicorn app.main:app
  ```

## 2. `503 AUTH_NOT_CONFIGURED` on API requests
- **Cause:** `API_AUTH_TOKEN` is empty or `.env` has not been created.
- **Fix:** Copy `.env.example` to `.env` in `.env` and set a non-empty `API_AUTH_TOKEN`.

## 3. `409 EMERGENCY_STOP_ACTIVE` after testing `/stop`
- **Cause:** Simulated software E-Stop latches until explicitly cleared.
- **Fix:** Call `POST /simulator/reset` (with valid Bearer token) to reset the simulator state.

## 4. `No devices available` in `flutter doctor`
- **Cause:** No physical Android phone is connected over USB (`adb`) and no AVD system image is created yet.
- **Fix:** Connect a physical Android device with USB Debugging enabled (recommended to save disk space), or create an AVD only if storage permits.

## 5. Connecting an Android Device to Local Backend
- **Physical Phone over USB:** Run `adb reverse tcp:8000 tcp:8000` so the Android app can reach `http://127.0.0.1:8000`, or bind uvicorn to your LAN IP and connect over local Wi-Fi (or secure HTTPS tunnel when approved).

## 6. Speech Recognition Unavailable or Offline Arabic Fails on Android
- **Cause:** Android `speech_to_text` depends on Google Speech Services (`RecognitionService`), and Egyptian Arabic (`ar_EG`) offline language packs are unavailable on many handsets.
- **Fix:** Disable **"Prefer offline recognition"** to allow network recognition, confirm internet access on the phone, or use the **manual text input** field directly below the transcript card.

## 7. Microphone Permission Permanently Denied
- **Cause:** User denied `RECORD_AUDIO` with "Don't ask again".
- **Fix:** Tap **Open App Settings** inside the error banner to grant Microphone permission manually.

## 8. Phone Cannot Connect to Laptop Over Wi-Fi (`BACKEND_UNREACHABLE` / WebView Error)
- **Cause:** Backend bound to `127.0.0.1` instead of `0.0.0.0`, Windows Firewall blocking TCP port `8000`, wrong LAN IPv4 address, or phone/laptop on different Wi-Fi networks (or AP isolation enabled on router).
- **Fix:**
  1. Run `ipconfig` on the laptop and enter the Wi-Fi IPv4 address in the app's **Settings** sheet.
  2. Start `uvicorn` with `--host 0.0.0.0 --port 8000`.
  3. Ensure Wi-Fi network profile is **Private** and allow TCP port `8000` in Windows Defender Firewall.
  4. Verify `http://<LAN-IP>:8000/health` loads in the phone's browser first.

## 9. Simulation Stream Shows `Reconnecting...` or `Disconnected`
- **Cause:** Wi-Fi drop, backend restarted, or invalid/missing `API_AUTH_TOKEN`.
- **Fix:** Verify `API_AUTH_TOKEN` matches `.env`, check the backend terminal, and tap **Reconnect** on the 3D Simulation screen.

## 10. Low disk space on `D:` drive
- **Cause:** `D:` has under 3 GB free.
- **Fix:** Keep all project files, Python `.venv`, Android Gradle build outputs, and Flutter project files on `C:` inside `voice_robot_arm`, and do not run `flutter upgrade`.
