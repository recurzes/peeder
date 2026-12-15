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
- `pause` / `resume` — pause or resume the 15s heartbeat to test 45s offline staleness detection
- `status` — print current simulated telemetry and synced config state
- `help` — list available commands
- `quit` (or `Ctrl+C`) — cleanly mark `isOnline: false` and exit (`kill -9` tests server-side `onDisconnect`)

## Config Sync Simulation

While running, the simulator watches `/devices/{deviceId}/desired_config`. Whenever the Flutter app saves a new configuration with a valid `updatedAt` timestamp:

1. Logs the received `schedules`, `portionSteps`, and `autoWaterEnabled` values (plus warnings if any field is out of bounds).
2. Waits `CONFIG_SYNC_DELAY_MS` (default `1000 ms`) to simulate ESP32 NVS flash persistence.
3. Writes `configSyncedAt: desiredConfig.updatedAt` and the current local `rtcTimeIso` to `/devices/{deviceId}/reported_state` (never mutating `desired_config`).
