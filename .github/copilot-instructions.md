<!-- .github/copilot-instructions.md - Guidance for AI coding agents -->
# Copilot instructions — Face Attendance (Flutter)

Purpose: short, actionable guidance so an AI agent can be immediately productive in this repo.

- **Big picture**: This is a Flutter mobile app (Android/iOS) for face-based attendance. Key runtime pieces:
  - App entry: `lib/main.dart` (initializes Firebase, FCM, local notifications).
  - UI pages: `lib/login_page/` (auth flows) and `lib/pages/` (home, check-in, identification, admin pages).
  - Global state: `lib/globals.dart` holds small global variables used across code (`gIPAddress`, `gUserLogin`, `gFcmToken`).
  - On-device ML: `google_mlkit_face_detection` + `camera` used in check-in/identification flows (see `checkin_page.dart`, `identification_page.dart`).
  - Networking: uses `http` package and server endpoints documented in `README.md` (e.g., POST `/login`, `/recognize`, `/recognize_station`).

- **Why these structural choices matter**
  - The project uses plain StatefulWidgets and global vars (no Provider/Bloc). Avoid large refactors to state management unless requested — prefer minimal, well-scoped changes.
  - Native integrations (FCM, notification sounds, camera, geolocation) are initialized in `main.dart` and require native resources/config (see notes below).

- **Critical files to inspect before changes**
  - `lib/main.dart` — Firebase/FCM init, notification channel (custom sound id `ring`).
  - `lib/globals.dart` — central mutable globals. Set `gIPAddress` to point the app at backend during local testing.
  - `pubspec.yaml` — dependencies (MLKit, camera, geolocator, firebase). Update here when adding packages.
  - `android/app/google-services.json` — Firebase config for Android (exists in repo).
  - `assets/` — app assets; `assets/beep-08b.wav` present but Android notification refers to `ring` raw resource (ensure `android/app/src/main/res/raw/ring.*` exists if adding a custom notification sound).

- **Developer workflows & commands**
  - Get deps: `flutter pub get`
  - Run (dev): `flutter run` (use a real device for camera/FCM); emulator may need Play Services for FCM.
  - Build release (Android): `flutter build apk --release` or `flutter build appbundle --release`
  - Obfuscate (optional): `flutter build appbundle --release --obfuscate --split-debug-info=build/debug`

- **Runtime & debugging notes**
  - FCM: token is captured and stored in `globals.gFcmToken` inside `lib/main.dart`. To test notifications, use a physical device or properly configured emulator.
  - Notification sound: `main.dart` uses `RawResourceAndroidNotificationSound('ring')` — ensure `android/app/src/main/res/raw/ring.*` exists or change to use an asset-based fallback.
  - Camera + ML: face detection runs locally with ML Kit; debugging must handle runtime permissions (uses `permission_handler`).
  - Location: uses `geolocator`/`geocoding` — GPS coordinates are included in recognize requests.

- **Project-specific conventions & patterns**
  - Minimal external state management: prefer editing small global variables rather than introducing new frameworks.
  - Page organization: keep UI screens under `lib/login_page/` and `lib/pages/` and wire them through `MaterialApp` navigation.
  - API usage is REST-style with endpoints described in `README.md`; query params like `page`/`limit` are commonly used.

- **When changing native/android files**
  - Update Gradle settings in `android/` (this repo uses Kotlin DSL `build.gradle.kts`).
  - Add native resources under `android/app/src/main/res/` (e.g., `raw/` for notification sound). After editing native files run `flutter clean` then `flutter pub get` and rebuild.

- **Small examples (what an AI agent can do safely)**
  - Set backend for local testing: edit `lib/globals.dart` and set `gIPAddress = "http://192.168.0.10:8000"`.
  - Add a logging statement when FCM token is obtained: modify `lib/main.dart` inside `FCMService.initFCM()`; keep changes minimal and compile.
  - When adding a package: update `pubspec.yaml` then run `flutter pub get` and run on device to check native permission flows.

- **Don't assume / caveats**
  - There is no global state manager (Provider/Bloc) — refactors are larger than they appear.
  - Some native resources referenced in code may be missing from `assets`; confirm `android` resources for notification sounds before enabling them.
  - Unit tests exist scaffolded via `flutter_test`, but most logic relies on hardware (camera, GPS, FCM) and will need integration/device tests.

If anything in this guidance is unclear or you'd like more detail (examples for editing a specific screen, or a checklist for adding a package/native resource), tell me which area to expand and I will iterate.
