# Firebase Setup, Rules Verification & Seeding Checklist

This guide covers the manual Firebase Console / CLI steps for Phase 1 (`05 · chore/firebase-setup`, `06 · chore/rtdb-rules`, and `07 · chore/seed-test-data`).

---

## 1. Provision Firebase Project & Services (`05`)

1. **Create Project:** In the [Firebase Console](https://console.firebase.google.com/), create a new project (stay on the **Spark** free plan until Phase 7 Cloud Functions).
2. **Create Realtime Database:**
   - Go to **Build → Realtime Database → Create Database**.
   - Select the region closest to your phone and ESP32 (e.g., `asia-southeast1` for PH). **Record this exact region** — Cloud Functions in Phase 7 must deploy to the same region.
   - Start in **Locked mode** (we will deploy `database.rules.json` below).
3. **Enable Email/Password Auth:**
   - Go to **Build → Authentication → Sign-in method**.
   - Enable **Email/Password** (leave Email link / passwordless disabled).
4. **Link Flutter Android App (`com.peeder.app`) via FlutterFire CLI:**
   ```bash
   # Install Firebase CLI (if not already installed) and sign in
   npm install -g firebase-tools
   firebase login

   # Activate FlutterFire CLI
   dart pub global activate flutterfire_cli

   # Generate lib/firebase_options.dart and android/app/google-services.json
   flutterfire configure --platforms=android --android-package-name=com.peeder.app
   ```
   - Verify `lib/firebase_options.dart` includes a non-empty `databaseURL` pointing to your regional RTDB instance (non-US RTDB instances require explicit `databaseURL`).
   - Verify `android/app/google-services.json` was generated (it is gitignored by default or can be kept local per your team's preference).

---

## 2. Deploy & Verify RTDB Security Rules (`06`)

The least-privilege RTDB rules are version-controlled in [`database.rules.json`](../database.rules.json) and wired in [`firebase.json`](../firebase.json).

Deploy via Firebase CLI (or paste `database.rules.json` into **Realtime Database → Rules**):

```bash
firebase use --add   # select your Firebase project
firebase deploy --only database
```

### Rules Playground Verification Matrix

After seeding the test accounts/data below, verify all 7 cases in **Realtime Database → Rules → Rules Playground**:

| # | Actor | Operation & Path | Expected |
| :--- | :--- | :--- | :--- |
| 1 | Unauthenticated | Read or Write `/` or `/devices/feeder-001` | **Denied** |
| 2 | Stranger UID (no matching `boundDeviceId`) | Read `/devices/feeder-001` | **Denied** |
| 3 | Owner UID | Write `/users/{ownerUid}/boundDeviceId` | **Denied** |
| 4 | Owner UID | Write `/devices/feeder-001/desired_config` | **Allowed** |
| 5 | Owner UID | Write `/devices/feeder-001/telemetry` | **Denied** |
| 6 | Device UID (`meta/deviceUid`) | Write `/devices/feeder-001/telemetry`, `reported_state`, `logs/test-log` | **Allowed** |
| 7 | Device UID (`meta/deviceUid`) | Write `/devices/feeder-001/desired_config` | **Denied** |

---

## 3. Seed Test Accounts & Sample Feeder Data (`07`)

1. **Create Auth Accounts** in **Build → Authentication → Users → Add user**:
   - **Test Owner account:** `owner@peeder.test` (copy its UID → `ownerUid`)
   - **Test Device account:** `device-001@peeder.test` (copy its UID → `deviceUid`)
2. **Import Sanitized Seed Template:**
   - Copy [`docs/seed-sample.json`](./seed-sample.json) to a local temporary file (never commit real UIDs/passwords or service account keys).
   - Replace `REPLACE_WITH_OWNER_UID` with `ownerUid` and `REPLACE_WITH_DEVICE_UID` with `deviceUid`.
   - In **Realtime Database → Data → ⋮ → Import JSON**, import the updated JSON at the database root `/`.
3. **Verify:**
   - `/users/{ownerUid}/boundDeviceId` equals `"feeder-001"`.
   - `/devices/feeder-001/meta/deviceUid` equals `deviceUid`.
   - `desired_config`, `reported_state`, `commands`, `telemetry`, and `logs` match [`docs/rtdb-contract.md`](./rtdb-contract.md).
