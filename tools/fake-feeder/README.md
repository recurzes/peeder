# Peeder Fake Feeder Simulator (`tools/fake-feeder`)

Lightweight Node.js CLI that signs in as the real ESP32 Firebase Auth device account, registers RTDB `onDisconnect()` presence, streams telemetry heartbeats every 15 seconds, and listens to `/devices/{deviceId}/desired_config` to acknowledge applied settings via `/devices/{deviceId}/reported_state/configSyncedAt` per `docs/rtdb-contract.md`.

## Setup

1. Install dependencies:
   ```bash
   cd tools/fake-feeder
   npm install
   ```
2. Copy `.env.example` to `.env` and fill in your Firebase project config + seeded device credentials (`device-001@peeder.test`):
   ```bash
   cp .env.example .env
   ```
3. Run the simulator:
   ```bash
   npm start
   ```

## Interactive Commands

While running, type any command into the terminal to test live Dashboard reactions:

- `food <0-100>` — update `foodLevelPct` immediately (e.g., `food 12` to test low-food warning)
- `water <OK|LOW|REFILLING|FAULT>` — cycle `waterState` immediately
- `tilt <on|off>` — toggle `tiltAlertActive` (turning `on` also activates `buzzerActive`)
- `buzzer <on|off>` — toggle `buzzerActive`
- `busy <on|off>` — toggle `reported_state/motorBusy` to test Feed Now & water queue lockouts
- `pause` / `resume` — pause or resume the 15s heartbeat to test 45s offline staleness detection
- `status` — print current simulated telemetry and synced config state
- `help` — list available commands
- `quit` (or `Ctrl+C`) — cleanly mark `isOnline: false` and exit (`kill -9` tests server-side `onDisconnect`)

## Config Sync Simulation

While running, the simulator watches `/devices/{deviceId}/desired_config`. Whenever the Flutter app saves a new configuration with a valid `updatedAt` timestamp:

1. Logs the received `schedules`, `portionSteps`, and `autoWaterEnabled` values (plus warnings if any field is out of bounds).
2. Waits `CONFIG_SYNC_DELAY_MS` (default `1000 ms`) to simulate ESP32 NVS flash persistence.
3. Writes `configSyncedAt: desiredConfig.updatedAt` and the current local `rtcTimeIso` to `/devices/{deviceId}/reported_state` (never mutating `desired_config`).

## Manual Feed Command Simulation

While running, the simulator watches `/devices/{deviceId}/commands/manualFeed`:

1. Hydrates `lastHandledManualFeedId` from `reported_state/lastCommand.commandId` on startup so already-processed commands are never re-run.
2. Checks command age (`Date.now() - createdAt > 30000 ms`). Stale commands report `reported_state/lastCommand = { commandId, status: "EXPIRED" }` without running the motor or writing a log.
3. For fresh commands, sets `reported_state/motorBusy = true` for `FEED_DURATION_MS` (default `3000 ms`), then clears `motorBusy = false`, reports `{ commandId, status: "EXECUTED" }`, decrements `foodLevelPct` slightly, and appends a `FEED_MANUAL` entry under `/devices/{deviceId}/logs`.

## Silence Alarm & Water Fault Recovery Simulation

- **Silence Alarm (`/devices/{deviceId}/commands/silenceAlarm`)**: Deduplicates by `commandId`, expires commands older than 30 seconds (`EXPIRED`) without clearing the buzzer, and for fresh commands sets `telemetry/buzzerActive = false` and reports `{ commandId, status: "EXECUTED" }`.
- **Manual Water (`/devices/{deviceId}/commands/manualWater`)**: Deduplicates and expires like the other commands. When `waterState = "LOW"` and the motor is free, simulates `REFILLING` for `FEED_DURATION_MS`, then sets `OK`, logs `WATER_REFILLED`, and reports `EXECUTED` last. Otherwise reports `EXECUTED` without opening the valve. Try it with `water LOW` and auto refill off.
- **Water Fault Recovery (`water FAULT` → Resume Auto Refill)**: When in `waterState = "FAULT"`, acknowledging `desired_config/autoWaterEnabled = false` followed by `autoWaterEnabled = true` clears the fault back to `waterState = "OK"` and logs a `WATER_REFILLED` entry.
