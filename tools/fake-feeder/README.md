# Peeder Fake Feeder Simulator (`tools/fake-feeder`)

Lightweight Node.js CLI that signs in as the real ESP32 Firebase Auth device account, registers RTDB `onDisconnect()` presence, and streams telemetry heartbeats every 15 seconds per `docs/rtdb-contract.md`.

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
- `status` — print current simulated telemetry state
- `help` — list available commands
- `quit` (or `Ctrl+C`) — cleanly mark `isOnline: false` and exit (`kill -9` tests server-side `onDisconnect`)
