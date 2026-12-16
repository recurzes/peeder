# Peeder V1 — Firebase Realtime Database (RTDB) Data Contract

| Field | Value |
| :--- | :--- |
| **Status** | Draft — Pending Joint Review (Mobile/Backend & ESP32 Firmware) |
| **Version** | 1.0 (V1 — Android Only, Single Feeder per Account) |
| **Owners** | Limbaro, Lance Sebastian O. (Mobile / Backend) & Santarin, Anex Von F. (ESP32 Firmware / Hardware) |

---

## 1. Purpose & System Overview

Because Peeder uses a **Serverless Cloud-Mediated Edge Architecture**, the Firebase Realtime Database (RTDB) JSON tree **is** the formal API contract between the **Flutter Mobile App**, **Firebase Cloud Functions**, and the **ESP32 Edge Controller**.

```text
Flutter App   ──writes──▶  desired_config, commands         ──streams──▶  ESP32
Flutter App   ◀──streams── reported_state, telemetry, logs  ◀──writes──   ESP32
User's Phone  ◀──FCM push─ Cloud Functions                  ◀──watches──  telemetry
```

### Global Conventions

| Convention | Rule |
| :--- | :--- |
| **Field Naming** | `camelCase` everywhere for field keys (`portionSteps`, `autoWaterEnabled`, `configSyncedAt`, `foodLevelPct`, `waterState`, `tiltAlertActive`, `buzzerActive`, `motorBusy`, `isOnline`, `lastSeenAt`). Container node names use the exact paths documented below (`desired_config`, `reported_state`). |
| **Timestamps** | Unix **epoch milliseconds** (`int64`), generated server-side via `ServerValue.timestamp` (`{ ".sv": "timestamp" }`) for all authoritative event times. **Firmware note:** divide by `1000` when comparing against DS3231 RTC Unix seconds, and always parse into a 64-bit integer (`int64_t` / `uint64_t`). |
| **Default Access** | Deny all by default at the RTDB root (`".read": false, ".write": false`). No unauthenticated access anywhere. |
| **Device Linking** | One owner account binds to one feeder (`1:1` in V1) via `/users/{uid}/boundDeviceId`, assigned manually in the Firebase Console / Admin SDK. **The mobile app cannot write `boundDeviceId`.** |
| **Credentials Boundary** | Wi-Fi SSID and password are stored strictly in ESP32 NVS flash and are **never** written to or read from Firebase RTDB. |

---

## 2. Strict Write Ownership Matrix

To prevent concurrent modification bugs and enforce least-privilege security rules, every RTDB path has a single authorized writer category:

| RTDB Path | Authorized Reader(s) | Authorized Writer(s) | Notes |
| :--- | :--- | :--- | :--- |
| `/users/{uid}/email` | Owner (`auth.uid == $uid`), Admin SDK | Owner (`auth.uid == $uid`) | Set on sign-up / profile sync. |
| `/users/{uid}/fcmToken` | Owner (`auth.uid == $uid`), Admin SDK | Owner (`auth.uid == $uid`) | Updated on token refresh; cleared (`""`) on sign-out. |
| `/users/{uid}/boundDeviceId` | Owner (`auth.uid == $uid`), Admin SDK | **Firebase Console / Admin SDK only** | Read-only to Flutter & ESP32; trusted by RTDB security rules for device authorization. |
| `/devices/{deviceId}/meta` | Owner (`boundDeviceId == $deviceId`), Device (`meta/deviceUid == auth.uid`) | **Firebase Console / Admin SDK only** | Provisioned once per hardware unit. |
| `/devices/{deviceId}/desired_config` | Owner, Device | **Flutter App (Owner) only** | Written atomically in a single `update()` call. |
| `/devices/{deviceId}/commands/manualFeed` | Owner, Device | **Flutter App (Owner) only** | Separate path so it cannot clobber `silenceAlarm`. |
| `/devices/{deviceId}/commands/silenceAlarm` | Owner, Device | **Flutter App (Owner) only** | Separate path so it cannot clobber `manualFeed`. |
| `/devices/{deviceId}/commands/manualWater` | Owner, Device | **Flutter App (Owner) only** | Manual bowl refill; separate path like the other commands. |
| `/devices/{deviceId}/reported_state` | Owner, Device | **ESP32 (Device account) only** | Sync acknowledgment, RTC diagnostic, `motorBusy`, and `lastCommand` result. |
| `/devices/{deviceId}/telemetry` | Owner, Device, Cloud Functions | **ESP32 (Device account) only** | Presence (`isOnline`, `lastSeenAt`) and live sensor/alarm snapshot. |
| `/devices/{deviceId}/logs/{logId}` | Owner, Device | **ESP32 (Device account) only** | Append-only event log; indexed on `timestamp`. |
| `/alert_cooldowns/{deviceId}/{alertType}` | **Cloud Functions (Admin SDK) only** | **Cloud Functions (Admin SDK) only** | Internal 15-minute FCM cooldown timestamps; denied to all client SDKs. |

---

## 3. RTDB Path & Field Specification

### 3.1 `/users/{uid}`

Stores the authenticated pet owner's profile metadata, push token, and static hardware binding.

| Field | Type | Required | Validation / Bounds | Writer | Description |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `email` | `string` | Yes | Non-empty valid email address | Owner | Owner's Firebase Auth email. |
| `fcmToken` | `string` | No (default `""`) | String (empty string `""` when signed out or unavailable) | Owner | Android Firebase Cloud Messaging registration token. |
| `boundDeviceId` | `string` | Provisioned | Non-empty device ID matching a key under `/devices` | Admin / Console only | Links the user to their single feeder. **Must remain non-writable by clients.** |

> **Indexing note:** Adding `".indexOn": ["boundDeviceId"]` on `/users` allows Cloud Functions to look up the owning user's `fcmToken` efficiently when an alert fires.

---

### 3.2 `/devices/{deviceId}/meta`

Static provisioning metadata for a physical feeder unit.

| Field | Type | Required | Validation / Bounds | Writer | Description |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `name` | `string` | Yes | Non-empty display string (e.g., `"Living Room Feeder"`) | Admin / Console only | Friendly name shown in the app. |
| `firmwareVersion` | `string` | Yes | SemVer string (e.g., `"1.0.0"`) | Admin / Console only | Provisioned firmware version string. |
| `deviceUid` | `string` | Yes | Firebase Auth UID of the dedicated ESP32 device account | Admin / Console only | Checked by RTDB rules (`meta/deviceUid == auth.uid`) to authorize device writes. |

---

### 3.3 `/devices/{deviceId}/desired_config`

Owner-authored feeding schedules, kibble portion calibration, and automatic water replenishment setting. Flutter writes the full object atomically in a single `update()` call with a fresh `updatedAt` server timestamp.

| Field | Type | Required | Validation / Bounds | Writer | Description |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `schedules` | `array<ScheduleSlot>` | Yes | **1 to 6 slots**; no duplicate `(hour, minute)` pairs | Owner | Daily local-time feeding schedule slots. |
| `schedules[i].id` | `string` | Yes | Non-empty unique identifier within `schedules` (e.g., `"slot-1"`) | Owner | Stable identifier for UI editing and diffing. |
| `schedules[i].hour` | `integer` | Yes | `0` – `23` (24-hour local RTC clock) | Owner | Trigger hour. |
| `schedules[i].minute` | `integer` | Yes | `0` – `59` | Owner | Trigger minute. |
| `schedules[i].enabled` | `boolean` | Yes | `true` \| `false` | Owner | Whether the ESP32 should dispense at this slot. |
| `portionSteps` | `integer` | Yes | `2048` – `10240` (`rotations × 2048`, where `rotations` is `1` – `5`) | Owner | Stepper motor steps per feeding (28BYJ-48 default `2048` steps/rotation; confirm on physical hardware). |
| `autoWaterEnabled` | `boolean` | Yes | `true` \| `false` | Owner | Enables automatic gravity-fed bowl refilling; also used in the two-step water `FAULT` recovery sequence. |
| `updatedAt` | `integer` | Yes | Epoch ms (`> 0`), written via `ServerValue.timestamp` | Owner | Server timestamp of the latest config write; echoed back by ESP32 in `reported_state/configSyncedAt`. |

> **RTDB Array Parsing Note:** Firebase RTDB may return small integer-indexed arrays as either a JSON array (`List` with possible `null` gaps) or a `Map` with stringified numeric keys (`"0"`, `"1"`, …). Both Flutter and firmware parsers should handle array/map representations defensively and validate bounds before persisting.

---

### 3.4 `/devices/{deviceId}/reported_state`

Device-authored acknowledgments, hardware mutex status, and command execution outcomes.

| Field | Type | Required | Validation / Bounds | Writer | Description |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `configSyncedAt` | `integer` | Yes | Epoch ms (`>= 0`); exact copy of `desired_config/updatedAt` | Device | Written **after** the ESP32 validates `desired_config` and commits it to NVS flash. |
| `rtcTimeIso` | `string` | Yes | ISO-8601 local wall-clock string (`YYYY-MM-DDTHH:MM:SS`) | Device | Current DS3231 RTC reading for remote clock verification. |
| `motorBusy` | `boolean` | Yes | `true` \| `false` (default `false`) | Device | Reflects the ESP32 software Actuator Mutex (`true` whenever the stepper or servo is active). |
| `lastCommand` | `object` | No | Present once at least one command has been processed | Device | Execution result of the most recently handled command. |
| `lastCommand.commandId` | `string` | Yes (if object present) | Matches `commands/*/commandId` | Device | Correlates result back to the specific command sent by Flutter. |
| `lastCommand.status` | `string` (enum) | Yes (if object present) | `"EXECUTED"` \| `"EXPIRED"` | Device | Outcome of processing `commandId`. |

---

### 3.5 `/devices/{deviceId}/commands`

One-shot expiring commands sent by the Flutter app. Commands live on **separate child paths** (`commands/manualFeed` and `commands/silenceAlarm`)—never a single `commands/active` node—so issuing one command can never overwrite the other.

The ESP32 **never** writes to `/commands/*`; it reports completion solely via `/devices/{deviceId}/reported_state/lastCommand`.

#### 3.5.1 `/devices/{deviceId}/commands/manualFeed`

| Field | Type | Required | Validation / Bounds | Writer | Description |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `commandId` | `string` | Yes | Non-empty unique ID (e.g., UUID v4) | Owner | Idempotency key; ESP32 ignores duplicate IDs. |
| `type` | `string` (enum) | Yes | `"MANUAL_FEED"` | Owner | Command discriminator. |
| `createdAt` | `integer` | Yes | Epoch ms via `ServerValue.timestamp` | Owner | Server creation time; ESP32 expires commands older than **30 seconds**. |

#### 3.5.1a `/devices/{deviceId}/commands/manualWater`

| Field | Type | Required | Validation / Bounds | Writer | Description |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `commandId` | `string` | Yes | Non-empty unique ID (e.g., UUID v4) | Owner | Idempotency key; ESP32 ignores duplicate IDs. |
| `type` | `string` (enum) | Yes | `"MANUAL_WATER"` | Owner | Command discriminator. |
| `createdAt` | `integer` | Yes | Epoch ms via `ServerValue.timestamp` | Owner | Server creation time; ESP32 expires commands older than **30 seconds**. |

#### 3.5.2 `/devices/{deviceId}/commands/silenceAlarm`

| Field | Type | Required | Validation / Bounds | Writer | Description |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `commandId` | `string` | Yes | Non-empty unique ID (e.g., UUID v4) | Owner | Idempotency key; ESP32 ignores duplicate IDs. |
| `type` | `string` (enum) | Yes | `"SILENCE_ALARM"` | Owner | Command discriminator. |
| `createdAt` | `integer` | Yes | Epoch ms via `ServerValue.timestamp` | Owner | Server creation time; ESP32 expires commands older than **30 seconds**. |

---

### 3.6 `/devices/{deviceId}/telemetry`

Live device presence, sensor readings, and active hardware alarm flags. Published on state transitions and on a **15-second heartbeat** while online.

| Field | Type | Required | Validation / Bounds | Writer | Description |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `isOnline` | `boolean` | Yes | `true` \| `false` (default `false`) | Device | Set `true` on connect; server-side `onDisconnect()` sets `false`. |
| `lastSeenAt` | `integer` | Yes | Epoch ms via `ServerValue.timestamp` | Device | Updated on connect and every 15s heartbeat. |
| `foodLevelPct` | `integer` / `number` | Yes | `0` – `100` (clamped) | Device | Estimated remaining dry kibble percentage from HC-SR04. Low-food alert fires when crossing `< 15`. |
| `foodDistanceCm` | `number` | No (diagnostic) | `>= 0.0` (cm) | Device | Median-filtered ultrasonic distance from sensor to kibble surface. |
| `waterState` | `string` (enum) | Yes | `"OK"` \| `"LOW"` \| `"REFILLING"` \| `"FAULT"` | Device | Current state of bowl hydration / refill valve. |
| `waterRawAdc` | `integer` | No (diagnostic) | `0` – `4095` (12-bit ESP32 ADC1) | Device | Median-filtered raw analog water-level sensor reading. |
| `tiltAlertActive` | `boolean` | Yes | `true` \| `false` (default `false`) | Device | `true` when debounced tilt ball switch triggers (≥ 500 ms continuous). |
| `buzzerActive` | `boolean` | Yes | `true` \| `false` (default `false`) | Device | `true` while the local 5V active buzzer is sounding; cleared locally or via `SILENCE_ALARM`. |

---

### 3.7 `/devices/{deviceId}/logs/{logId}`

Chronological append-only activity log written by the ESP32 (`logId` is a Firebase push key or chronological ID).

- **RTDB Rules Index:** Must configure `".indexOn": ["timestamp"]` on `/devices/$deviceId/logs`.
- **App Query Pattern:** Flutter queries `orderByChild("timestamp").limitToLast(30)` so initial load size stays constant as history grows.

| Field | Type | Required | Validation / Bounds | Writer | Description |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `type` | `string` (enum) | Yes | See [Section 4](#4-enum-reference) | Device | Machine-readable event category for icons and filtering. |
| `message` | `string` | Yes | Non-empty human-readable summary | Device | Short description displayed in the History tab (e.g., `"Dispensed 1 portion"`). |
| `timestamp` | `integer` | Yes | Epoch ms via `ServerValue.timestamp` | Device | Event creation time used for ordering and relative-time display. |

---

### 3.8 `/alert_cooldowns/{deviceId}/{alertType}` (Internal — Cloud Functions Only)

Server-only metadata managed exclusively via the Firebase Admin SDK inside Cloud Functions to enforce a **15-minute (`900,000 ms`)** per-alert-type cooldown against noisy sensor jitter. Storing cooldowns at a top-level admin-only path keeps client RTDB rules simple and prevents any client tampering.

| Field / Node | Type | Validation / Bounds | Writer | Description |
| :--- | :--- | :--- | :--- | :--- |
| `{alertType}` key | `string` (enum) | `"LOW_FOOD"` \| `"TILT"` \| `"WATER_FAULT"` | Cloud Functions (Admin SDK) | Alert category. |
| `lastAlertSentAt` | `integer` | Epoch ms (`Date.now()`) | Cloud Functions (Admin SDK) | Timestamp of the last FCM notification dispatched for this device + alert type. |

---

## 4. Enum Reference

| Field Path | Allowed Values | Notes |
| :--- | :--- | :--- |
| `telemetry/waterState` | `"OK"`, `"LOW"`, `"REFILLING"`, `"FAULT"` | Clients should map unrecognized values to an `unknown` fallback rather than crashing. |
| `commands/manualFeed/type` | `"MANUAL_FEED"` | Fixed value for manual feed commands. |
| `commands/silenceAlarm/type` | `"SILENCE_ALARM"` | Fixed value for alarm silence commands. |
| `commands/manualWater/type` | `"MANUAL_WATER"` | Fixed value for manual water refill commands. |
| `reported_state/lastCommand/status` | `"EXECUTED"`, `"EXPIRED"` | Written by ESP32 only. |
| `logs/{logId}/type` | `"FEED_SCHEDULED"`, `"FEED_MANUAL"`, `"WATER_REFILLED"`, `"ALERT_TILT"`, `"ALERT_LOW_FOOD"`, `"ALERT_VALVE_TIMEOUT"` | Clients should map unrecognized values to an `unknown` fallback for forward compatibility. |
| `alert_cooldowns/{deviceId}/{alertType}` | `"LOW_FOOD"`, `"TILT"`, `"WATER_FAULT"` | Internal Cloud Functions keys (Admin SDK only). |

---

## 5. Behavioral Contracts & Cross-System Workflows

### 5.1 Configuration Sync Handshake
1. User edits schedules (`1–6` slots, no duplicate times), portion (`1–5` rotations → `portionSteps = rotations × 2048`), or `autoWaterEnabled` in Flutter and taps **Save**.
2. Flutter atomically writes `/devices/{deviceId}/desired_config` with `updatedAt: ServerValue.timestamp`.
3. ESP32 receives the stream update, validates field bounds, writes the configuration to NVS (`Preferences`), and copies the exact `desired_config/updatedAt` integer into `/devices/{deviceId}/reported_state/configSyncedAt`.
4. Flutter displays **"Synced to Feeder"** when `desired_config.updatedAt > 0 && reported_state.configSyncedAt == desired_config.updatedAt`; otherwise it displays **"Waiting for feeder"**.

### 5.2 Presence & Offline Detection
1. On RTDB connect, the ESP32 registers an `onDisconnect()` operation setting `/devices/{deviceId}/telemetry/isOnline` to `false`, then writes `isOnline: true` and `lastSeenAt: ServerValue.timestamp`.
2. Every **15 seconds**, the ESP32 refreshes `telemetry/lastSeenAt` via `ServerValue.timestamp`.
3. Flutter streams `.info/serverTimeOffset` (ms) and evaluates online status periodically using:
   - `estimatedServerNowMs = phoneNowMs + serverTimeOffsetMs`
   - **Offline** if `isOnline == false` **OR** `lastSeenAt <= 0` **OR** `(estimatedServerNowMs - lastSeenAt) > 45_000` (45 seconds = 3× heartbeat).
4. While offline, Flutter displays **"Offline: running on local RTC"** and disables remote action buttons (`Feed Now`, `Silence Alarm`, `Resume Auto Refill`).

### 5.3 Command Execution, Idempotency & 30-Second Expiry
1. Flutter generates a unique `commandId` and writes `{ commandId, type, createdAt: ServerValue.timestamp }` to `commands/manualFeed` or `commands/silenceAlarm`.
2. On receiving a command event, the ESP32:
   - Checks `commandId` against its stored `lastExecutedCommandId` (persisted in RAM/NVS). If identical, ignores the replay.
   - Computes command age in seconds: `ageSec = rtcUnixSec - (createdAtMs / 1000)`.
   - If `ageSec > 30`: discards the command without actuating hardware and writes `reported_state/lastCommand = { commandId, status: "EXPIRED" }`.
   - If `ageSec <= 30`:
     - **`MANUAL_FEED`**: acquires the Actuator Mutex (`reported_state/motorBusy = true`), runs `portionSteps` on the stepper, logs a `FEED_MANUAL` entry under `logs/`, clears `motorBusy = false`, and writes `reported_state/lastCommand = { commandId, status: "EXECUTED" }`.
     - **`MANUAL_WATER`**: if `telemetry/waterState == "LOW"`, runs the same refill routine as §5.4 (mutex, `REFILLING`, valve, 30 s safety timer) **regardless of `autoWaterEnabled`**. On success sets `waterState = "OK"` and logs `WATER_REFILLED`; on timeout sets `waterState = "FAULT"` and logs `ALERT_VALVE_TIMEOUT`. If the bowl is not `LOW` (or is in `FAULT`), the valve stays closed. In every case write `reported_state/lastCommand = { commandId, status: "EXECUTED" }` **after** the final `waterState`, since the app reads `waterState` to tell success from timeout.
     - **`SILENCE_ALARM`**: turns off the 5V buzzer, sets `telemetry/buzzerActive = false`, and writes `reported_state/lastCommand = { commandId, status: "EXECUTED" }`.
3. `MANUAL_FEED` and `MANUAL_WATER` share `reported_state/lastCommand`, so Flutter never has both in flight. **Dispense water** is enabled only while online, `waterState == "LOW"`, and `motorBusy == false`.
4. For `MANUAL_FEED`, Flutter locks the **Feed Now** button while pending, offline, or `motorBusy == true`, and unlocks upon receiving matching `lastCommand.commandId` (`EXECUTED` / `EXPIRED`) or a **35-second** UI failsafe timeout.

### 5.4 Water Refill Timeout (`FAULT`) & Two-Step Recovery
1. When `autoWaterEnabled == true` and bowl water reads `LOW`, the ESP32 acquires the Actuator Mutex (`motorBusy = true`), sets `waterState = "REFILLING"`, opens the 28BYJ-48 stepper valve, and starts a hard **30-second safety timer**.
2. If the bowl sensor does not reach `OK` within 30 seconds (empty reservoir or faulty sensor), the ESP32 immediately closes the valve, clears `motorBusy = false`, pauses auto-refill internally, sets `telemetry/waterState = "FAULT"`, and logs `ALERT_VALVE_TIMEOUT`.
3. Leaving `autoWaterEnabled: true` does **not** clear `FAULT` (preventing an endless valve-opening loop).
4. **Recovery handshake:** After the owner checks the reservoir and bowl sensor and taps **Resume Auto Refill** in Flutter:
   1. Flutter writes `desired_config` with `autoWaterEnabled: false` and a fresh `updatedAt`.
   2. Flutter waits until `reported_state/configSyncedAt == updatedAt` (confirming ESP32 acknowledged the off state).
   3. Flutter writes `desired_config` with `autoWaterEnabled: true` and a fresh `updatedAt`.
   4. Upon syncing the off → on transition, ESP32 exits `FAULT` and resumes normal water-level monitoring.

### 5.5 Push Notification Edge Triggers & Cooldowns (Cloud Functions)
Each alert function fires only on a **state edge transition** AND when outside the **15-minute (`900,000 ms`)** cooldown window stored in `/alert_cooldowns/{deviceId}/{alertType}`:

| Alert Type | Watched RTDB Path | Edge Trigger Condition |
| :--- | :--- | :--- |
| `LOW_FOOD` | `/devices/{deviceId}/telemetry/foodLevelPct` | `(before == null \|\| before >= 15) && after < 15` |
| `TILT` | `/devices/{deviceId}/telemetry/tiltAlertActive` | `before !== true && after === true` |
| `WATER_FAULT` | `/devices/{deviceId}/telemetry/waterState` | `before !== "FAULT" && after === "FAULT"` |

---

## 6. Firmware Alignment Notes (ESP32 / Anex)

1. **Use `FirebaseClient`, NOT `Firebase-ESP-Client`:**
   - Mobizt's older `Firebase-ESP-Client` library is deprecated. Build the ESP32 firmware against **`FirebaseClient`** (async TLS stream + REST support).
2. **64-bit Millisecond Timestamps & DS3231 RTC Conversion:**
   - All RTDB timestamps (`updatedAt`, `createdAt`, `lastSeenAt`, `configSyncedAt`, `timestamp`) are **epoch milliseconds** (`~1.7 × 10^12`), which overflow 32-bit integers. Always deserialize them into `int64_t` / `uint64_t`.
   - Because DS3231 RTC Unix time is in **seconds**, divide RTDB timestamps by `1000` before comparing:
     ```cpp
     int64_t createdSec = createdAtMs / 1000LL;
     int64_t ageSec = static_cast<int64_t>(rtcNowUnixSec) - createdSec;
     bool isExpired = (ageSec > 30);
     ```
   - Sync the DS3231 RTC against NTP upon Wi-Fi connection/reconnection so clock skew stays well below the 30-second command window.
3. **30-Second Command Expiry & Idempotency:**
   - Track `lastExecutedCommandId` (per command channel or a small ring buffer in RAM/NVS) so stream reconnects never re-run an already handled `MANUAL_FEED`, `MANUAL_WATER` or `SILENCE_ALARM`.
   - Never execute a command older than 30 seconds; always report `{ commandId, status: "EXPIRED" }` under `reported_state/lastCommand`.
4. **Actuator Mutex (`reported_state/motorBusy`):**
   - The 28BYJ-48 stepper motor and SG90 servo motor share the 5V power rail and must **never** run concurrently.
   - Guard both actuators with a single software mutex reflected at `reported_state/motorBusy`. Queue water refills behind an active feed (and vice versa).
   - If the debounced tilt ball switch triggers (≥ 500 ms), immediately abort any active motor cycle, activate the 5V buzzer, set `telemetry/tiltAlertActive = true` and `telemetry/buzzerActive = true`, and log `ALERT_TILT`.
5. **Non-Blocking Execution & Offline Autonomy:**
   - Avoid `delay()` in the main loop; drive `AccelStepper` and `ESP32Servo` via non-blocking state machines so Firebase streams and TCP keep-alives do not drop.
   - Persist `schedules`, `portionSteps`, `autoWaterEnabled`, and `lastTriggeredMinute` in ESP32 NVS (`Preferences`) before writing `reported_state/configSyncedAt`, so scheduled feeds continue offline and never double-fire within the same minute after a power flicker.
   - Validate incoming `desired_config` bounds (`1–6` schedules, `0 <= hour <= 23`, `0 <= minute <= 59`, `2048 <= portionSteps <= 10240`) before committing to NVS.
6. **Device Authentication:**
   - Authenticate the ESP32 using its dedicated Firebase Auth Email/Password device account whose UID matches `/devices/{deviceId}/meta/deviceUid`.
   - Keep Wi-Fi credentials strictly in NVS—never upload them to RTDB.

---

## 7. Complete Sample JSON Tree (Seed Template)

This copy-pasteable JSON tree covers both `/users/{uid}` and a complete `/devices/{deviceId}` object. It is ready to import into the Firebase RTDB Console (after replacing `owner_uid_example` and `device_uid_example` with real Firebase Auth UIDs) and reuse in branch `07 · chore/seed-test-data`.

```json
{
  "users": {
    "owner_uid_example": {
      "email": "owner@example.com",
      "fcmToken": "",
      "boundDeviceId": "feeder-001"
    }
  },
  "devices": {
    "feeder-001": {
      "meta": {
        "name": "Living Room Feeder",
        "firmwareVersion": "1.0.0",
        "deviceUid": "device_uid_example"
      },
      "desired_config": {
        "schedules": [
          {
            "id": "slot-1",
            "hour": 8,
            "minute": 0,
            "enabled": true
          },
          {
            "id": "slot-2",
            "hour": 18,
            "minute": 0,
            "enabled": true
          }
        ],
        "portionSteps": 2048,
        "autoWaterEnabled": true,
        "updatedAt": 1734150000000
      },
      "reported_state": {
        "configSyncedAt": 1734150000000,
        "rtcTimeIso": "2026-12-14T08:00:00",
        "motorBusy": false,
        "lastCommand": {
          "commandId": "cmd-000",
          "status": "EXECUTED"
        }
      },
      "commands": {
        "manualFeed": {
          "commandId": "cmd-000",
          "type": "MANUAL_FEED",
          "createdAt": 1734150000000
        },
        "silenceAlarm": {
          "commandId": "cmd-001",
          "type": "SILENCE_ALARM",
          "createdAt": 1734150000000
        }
      },
      "telemetry": {
        "isOnline": true,
        "lastSeenAt": 1734150000000,
        "foodLevelPct": 85,
        "foodDistanceCm": 6.5,
        "waterState": "OK",
        "waterRawAdc": 2400,
        "tiltAlertActive": false,
        "buzzerActive": false
      },
      "logs": {
        "log-001": {
          "type": "FEED_SCHEDULED",
          "message": "Dispensed 1 portion",
          "timestamp": 1734150000000
        },
        "log-002": {
          "type": "WATER_REFILLED",
          "message": "Water bowl refilled to OK",
          "timestamp": 1734153600000
        },
        "log-003": {
          "type": "FEED_MANUAL",
          "message": "Manual feed dispensed 1 portion",
          "timestamp": 1734157200000
        }
      }
    }
  }
}
```

---

## 8. Joint Review & Hardware Calibration Checklist (With Anex)

Before starting firmware or Flutter implementation, confirm the following items together:

- [ ] **Field names & paths:** Both sides agree on all `camelCase` field names, separate `commands/manualFeed` and `commands/silenceAlarm` paths, and `reported_state/lastCommand` reporting.
- [ ] **28BYJ-48 stepper calibration:** Confirm actual steps per full auger rotation on the physical motor/driver (`2048` full-step vs `4096` half-step) and verify that `1–5` rotations produce appropriate kibble portions.
- [ ] **HC-SR04 hopper mapping:** Record empty (`0%`) and full (`100%`) `foodDistanceCm` bench measurements inside the physical hopper enclosure.
- [ ] **Water sensor ADC1 thresholds:** Record `waterRawAdc` values on the chosen ESP32 ADC1 pin (GPIO 32–39) for `LOW` vs `OK` bowl depth, and verify the 30-second stepper valve timeout is sufficient to refill the bowl from `LOW` to `OK`.
- [ ] **Tilt & buzzer behavior:** Confirm 500 ms tilt debounce duration and whether clearing the tilt condition (setting feeder upright) clears `tiltAlertActive` automatically while keeping `buzzerActive` controllable via `SILENCE_ALARM`.
- [ ] **Firebase library:** Confirm ESP32 firmware uses `FirebaseClient` (not `Firebase-ESP-Client`) with 64-bit millisecond timestamps and `onDisconnect()` presence.
