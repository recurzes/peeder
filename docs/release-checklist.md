# Peeder V1 — Crashlytics Verification & Release APK Checklist (`46` & `49`)

## 1. Firebase & Crashlytics Verification (`46`)

1. Ensure FlutterFire has generated the real Android config (`lib/firebase_options.dart` and `android/app/google-services.json`):
   ```bash
   flutterfire configure --platforms=android --android-package-name=com.peeder.app
   ```
   > Once `android/app/google-services.json` exists, `android/app/build.gradle.kts` automatically applies `com.google.gms.google-services` and `com.google.firebase.crashlytics`.
2. In `lib/main.dart`, global error handlers (`FlutterError.onError` and `PlatformDispatcher.instance.onError`) are already wired via `CrashReporting.installCrashlytics()` (collection enabled in release/profile builds).
3. To verify end-to-end Crashlytics reporting once on a test build:
   - Temporarily trigger `FirebaseCrashlytics.instance.crash()` in a release/profile build on a test device, reopen the app so the report uploads, confirm the crash appears in **Firebase Console → Crashlytics**, and remove the temporary trigger before building the final APK.

---

## 2. Release Keystore & Signing Setup (`49`)

1. **Generate your private upload keystore outside the repository:**
   ```bash
   keytool -genkey -v \
     -keystore ~/.android/peeder-release.jks \
     -keyalg RSA -keysize 2048 -validity 10000 -alias peeder
   ```
2. **Create `android/key.properties` (gitignored):**
   ```bash
   cp android/key.properties.example android/key.properties
   # Fill in storePassword, keyPassword, keyAlias, and the absolute storeFile path
   ```
3. **Register Release SHA-1 / SHA-256 Fingerprints** in **Firebase Console → Project Settings → Android App (`com.peeder.app`)**:
   ```bash
   keytool -list -v -keystore ~/.android/peeder-release.jks -alias peeder
   ```
4. **Verify secrets are NOT tracked by git:**
   ```bash
   git status --ignored
   # Confirm android/key.properties, *.jks, *.keystore are NEVER staged or tracked.
   ```

---

## 3. Build & Clean-Install Smoke Test (`49`)

1. Run static analysis and all automated tests:
   ```bash
   flutter analyze
   flutter test
   (cd functions && npm test)
   ```
2. Build the signed release APK (with R8 shrinking + `android/app/proguard-rules.pro`):
   ```bash
   flutter build apk --release
   ```
3. Output path: `build/app/outputs/flutter-apk/app-release.apk`.
4. Uninstall any existing debug build on a physical Android phone, install `app-release.apk`, and verify the complete smoke test:
   - [ ] App launches with `"Peeder"` label and warm-amber paw launcher icon.
   - [ ] Sign in succeeds and restores session across app restart.
   - [ ] Schedule/portion/auto-refill save transitions `Waiting for feeder` → `Synced to Feeder`.
   - [ ] `Feed now` dispenses, locks cleanly, unlocks on `EXECUTED`, and logs to `History`.
   - [ ] Push notification arrives and tapping opens the intended tab; signing out clears `fcmToken`.
