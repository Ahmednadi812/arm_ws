# Android App Update, Build & Release Guide

> **Platform Policy:** `flutter_app/` targets **Android only** (`flutter_app/android/`). Do **not** add Windows Desktop, Web, or iOS platforms, and do **not** run `flutter upgrade` against `<FLUTTER_SDK>`.

---

## 1. Build a Debug APK (Safe for Daily Testing & Wi-Fi LAN HTTP)

Run from PowerShell:

```powershell
Set-Location voice_robot_arm\flutter_app
flutter pub get --suppress-analytics
flutter analyze --suppress-analytics
flutter build apk --debug --suppress-analytics
```

### Generated APK Location
- `flutter_app\build\app\outputs\flutter-apk\app-debug.apk`
- Notice `flutter_app/.gitignore` and root `.gitignore` ignore `build/` automatically so large binaries are never committed.

---

## 2. Install Updates Without Losing Local App Settings

When updating a debug build on the same phone with the same package ID (`com.example.voice_robot_arm`) and the same debug keystore:

```powershell
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" install -r "flutter_app\build\app\outputs\flutter-apk\app-debug.apk"
```

- Using `install -r` **replaces the APK while keeping app data**, including your saved backend URL and API Token inside `FlutterSecureStorage` (`SecureSettingsRepository`).
- **Exception:** Only if you uninstall the app manually (`adb uninstall`) or switch signing keys (e.g., from Debug key to Release keystore) does Android require uninstalling first, which clears stored settings and requires re-entering the IP and API Token once.

---

## 3. Debug vs. Release Network Security Behavior (Very Important!)

Inspecting the actual Android manifests and XML configs explains why **Debug** vs. **Release** behave differently:

| Build Type | Config File Applied | HTTP (`cleartext`) Allowed? | Real-World Effect |
|---|---|---|---|
| **Debug APK** | `flutter_app/android/app/src/debug/res/xml/network_security_config.xml` | **Yes (`cleartextTrafficPermitted="true"`)** | Allows `http://192.168.1.x:8000` and `ws://192.168.1.x:8000/ws/simulator` inside both `RobotApiClient` and Android `WebViewWidget` on your private LAN. |
| **Release APK / AAB** | `flutter_app/android/app/src/main/res/xml/network_security_config.xml` | **Blocked (`false`)** globally; permitted **only** for `127.0.0.1`, `localhost`, and `10.0.2.2` | Plain `http://192.168.1.x:8000` over Wi-Fi is **intentionally blocked** by Android OS in release builds unless you serve FastAPI over HTTPS/WSS (`https://` + `wss://`) or tunnel over USB (`127.0.0.1`). |

Keep this security rule as-is: plain HTTP belongs only in local debug development, never in shipped release builds.

---

## 4. Future Release Build & Signing Guide (Do Not Publish Yet)

Currently `flutter_app/android/app/build.gradle.kts` (`buildTypes.release`) temporarily uses `signingConfigs.getByName("debug")` so local `flutter build apk --release` tests can compile, and Google Play publishing is **not** set up or requested.

When you later decide to build a proper release APK or App Bundle (`.aab`) for distribution:

1. **Generate a private upload keystore** safely outside the repository (or inside `android/app/`, never committed):
   ```powershell
   keytool -genkey -v -keystore $HOME\.android\voicerobotarm-upload.jks -storetype JKS -keyalg RSA -keysize 2048 -validity 10000 -alias voicerobotarm
   ```
2. **Create `flutter_app/android/key.properties`** referencing your keystore path and passwords (never commit it!).
3. **Update `flutter_app/android/app/build.gradle.kts`** to read `key.properties` cleanly instead of `signingConfigs.getByName("debug")`.
4. **Confirm `.gitignore` protection:** `flutter_app/android/.gitignore` already ignores:
   - `key.properties`
   - `**/*.keystore`
   - `**/*.jks`
   - `/local.properties`
5. **Build locally for verification only** (do not upload to Google Play unless ready):
   ```powershell
   Set-Location voice_robot_arm\flutter_app
   flutter build apk --release --suppress-analytics
   # Or for an App Bundle:
   flutter build appbundle --release --suppress-analytics
   ```
6. **Test the release build thoroughly on a physical Android phone:**
   - Remember release builds forbid LAN `http://192.168.x.x` (`network_security_config.xml`): test release over **HTTPS/WSS** or **`adb reverse tcp:8000 tcp:8000` (`http://127.0.0.1:8000`)**.
   - Test cold launch, microphone permission grant/denial, Arabic (`ar_EG`) and English (`en_US`) recognition, embedded WebView rendering, and E-Stop.
