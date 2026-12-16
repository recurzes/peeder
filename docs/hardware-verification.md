# Peeder V1 — Real ESP32 Integration & Failure Drills Runbook (`47` & `48`)

Execute this checklist with `tools/fake-feeder` **completely stopped** and the physical ESP32 feeder powered by its external **9V–12V 2A** supply (not USB-only).

---

## 1. Real ESP32 End-to-End Integration (`47 · test/real-device`)

### Firmware Contract Checkpoints (with Anex)

- [ ] ESP32 firmware uses `FirebaseClient` (not deprecated `Firebase-ESP-Client`) and signs in with `/devices/{deviceId}/meta/deviceUid`.
- [ ] All RTDB paths and field keys match [`docs/rtdb-contract.md`](./rtdb-contract.md) (`camelCase`, `commands/manualFeed`, `commands/silenceAlarm`, `reported_state/lastCommand`, `reported_state/motorBusy`, `reported_state/configSyncedAt`).
- [ ] Timestamps are 64-bit epoch milliseconds; ESP32 divides by `1000` when comparing against DS3231 RTC seconds.
- [ ] 28BYJ-48 rotation step count (`portionSteps = rotations × 2048`) dispenses the expected physical kibble portion.
- [ ] Stepper motor and SG90 water servo never run simultaneously (`reported_state/motorBusy` mutex holds).

### Live Integration Matrix

| # | Flow | Expected Outcome | Status | Notes |
| :--- | :--- | :--- | :---: | :--- |
| 1 | **Telemetry Stream** | `Feeder online`, `lastSeenAt` heartbeat every 15s, live HC-SR04 `foodLevelPct`, and analog `waterState` update in app. | [ ] | |
| 2 | **Settings Sync** | Save schedules, portion rotations, and `autoWaterEnabled` → badge flips `Waiting for feeder` → `Synced to Feeder`; Serial Monitor confirms NVS write. | [ ] | |
| 3 | **Manual Feed Now** | Tap `Feed now` → button locks in `Dispensing…` → stepper rotates exact portion → unlocks with `Meal dispensed!` → `FEED_MANUAL` appears live at top of History. | [ ] | |
| 3a | **Manual Dispense Water** | Turn auto refill off, lower the bowl to `LOW` → tap `Dispense water` → `Refilling…` → valve opens until the sensor reads `OK` (30 s max) → `Water bowl refilled` → `WATER_REFILLED` in History. With an empty reservoir: valve closes at 30 s, `FAULT`, app shows `Bowl did not fill`. | [ ] | |
| 4 | **Alerts & Silence Alarm** | Trigger tilt or low-food alarm → banner + 5V buzzer + FCM push arrive → tap `Silence alarm` → physical 5V buzzer stops. | [ ] | |
| 5 | **Sign-Out Privacy** | Sign out → `/users/{uid}/fcmToken` clears to `""` → subsequent hardware alert sends zero push notifications to phone. | [ ] | |

---

## 2. Live Failure Mode Chaos Drills (`48 · test/failure-drills`)

> App-side lockout, expiry, tilt, and water recovery behaviors are also verified automatically in `test/features/dashboard/failure_drills_test.dart`.

| Drill | Procedure | Pass Criteria | Status | Notes |
| :--- | :--- | :--- | :---: | :--- |
| **Drill 1 — Wi-Fi Off During Feed Now (30s Expiry)** | Drop feeder Wi-Fi/hotspot; verify `Offline: running on local RTC` within 45s. Send `manualFeed` right as Wi-Fi drops, wait > 35s, then restore Wi-Fi. | Zero late kibble dump upon reconnect; `reported_state/lastCommand` reports `EXPIRED` (or app unlocked cleanly at 35s timeout). | [ ] | |
| **Drill 2 — Power Cycle & Offline Scheduled Feed** | Unplug and repower ESP32 with Wi-Fi disabled; wait for a scheduled feeding minute on DS3231 RTC; power-cycle again within the same minute. | Schedule survives in NVS flash, dispenses once on time without Wi-Fi, and `lastTriggeredMinute` prevents double-feeding in the same minute. | [ ] | |
| **Drill 3 — Empty Water Reservoir (30s Valve Fault & Resume)** | Trigger `LOW` bowl water with an empty reservoir; wait 30s; then refill reservoir and tap `Resume auto refill` in app. | Stepper valve closes at 30s, `waterState` becomes `FAULT`, auto-refill pauses, push alert arrives, and `off → sync → on` clears `FAULT` safely. | [ ] | |
| **Drill 4 — Tipped Feeder** | Tip feeder past tilt switch threshold (> 500 ms), including once mid-dispense; upright feeder and tap `Silence alarm`. | Active motor aborts immediately, 5V buzzer sounds, `Feeder tipped over` banner + push fire, and `Silence alarm` stops buzzer cleanly. | [ ] | |

> Resolve any hardware/contract mismatch discovered during testing in small, focused `fix/<issue>` branches.
