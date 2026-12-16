import 'dotenv/config';
import readline from 'node:readline';
import { initializeApp } from 'firebase/app';
import { getAuth, signInWithEmailAndPassword } from 'firebase/auth';
import {
  get,
  getDatabase,
  goOffline,
  onDisconnect,
  onValue,
  push,
  ref,
  serverTimestamp,
  update,
} from 'firebase/database';

const VALID_WATER_STATES = new Set(['OK', 'LOW', 'REFILLING', 'FAULT']);
const STEPS_PER_ROTATION = 2048;
const MIN_PORTION_STEPS = 1 * STEPS_PER_ROTATION;
const MAX_PORTION_STEPS = 5 * STEPS_PER_ROTATION;
const MIN_SCHEDULE_SLOTS = 1;
const MAX_SCHEDULE_SLOTS = 6;
const COMMAND_EXPIRY_MS = 30000;

function requireEnv(name) {
  const value = process.env[name]?.trim();
  if (!value || value.startsWith('REPLACE_WITH_')) {
    console.error(`Missing or placeholder environment variable: ${name}`);
    console.error('Copy tools/fake-feeder/.env.example to .env and fill in real values.');
    process.exit(1);
  }
  return value;
}

const firebaseConfig = {
  apiKey: requireEnv('FIREBASE_API_KEY'),
  authDomain: requireEnv('FIREBASE_AUTH_DOMAIN'),
  databaseURL: requireEnv('FIREBASE_DATABASE_URL'),
  projectId: requireEnv('FIREBASE_PROJECT_ID'),
  appId: requireEnv('FIREBASE_APP_ID'),
};

const deviceEmail = requireEnv('DEVICE_EMAIL');
const devicePassword = requireEnv('DEVICE_PASSWORD');
const deviceId = (process.env.DEVICE_ID || 'feeder-001').trim();
const heartbeatMs = Math.max(
  1000,
  Number.parseInt(process.env.HEARTBEAT_MS || '15000', 10) || 15000,
);
const rawConfigSyncDelayMs = Number.parseInt(
  process.env.CONFIG_SYNC_DELAY_MS ?? '1000',
  10,
);
const configSyncDelayMs = Math.max(
  0,
  Number.isNaN(rawConfigSyncDelayMs) ? 1000 : rawConfigSyncDelayMs,
);
const rawFeedDurationMs = Number.parseInt(
  process.env.FEED_DURATION_MS ?? '3000',
  10,
);
const feedDurationMs = Math.max(
  0,
  Number.isNaN(rawFeedDurationMs) ? 3000 : rawFeedDurationMs,
);

const initialFoodPct = clampPct(
  Number.parseInt(process.env.INITIAL_FOOD_PCT || '85', 10),
);
const initialWaterRaw = (process.env.INITIAL_WATER_STATE || 'OK')
  .trim()
  .toUpperCase();

const state = {
  foodLevelPct: Number.isNaN(initialFoodPct) ? 85 : initialFoodPct,
  waterState: VALID_WATER_STATES.has(initialWaterRaw) ? initialWaterRaw : 'OK',
  tiltAlertActive: false,
  buzzerActive: false,
  heartbeatPaused: false,
  motorBusy: false,
  configSyncedAt: null,
  syncedConfig: null,
  waterFaultResetSynced: false,
  lastHandledManualFeedId: null,
  lastHandledSilenceAlarmId: null,
  lastHandledManualWaterId: null,
  lastCommand: null,
};

function clampPct(value) {
  return Math.max(0, Math.min(100, Math.round(value)));
}

function estimateFoodDistanceCm(pct) {
  // 100% full ~= 3.0 cm, 0% empty ~= 28.0 cm
  return Number((3.0 + ((100 - pct) / 100) * 25.0).toFixed(1));
}

function estimateWaterRawAdc(waterState) {
  switch (waterState) {
    case 'OK':
      return 2400;
    case 'REFILLING':
      return 1650;
    case 'LOW':
      return 780;
    case 'FAULT':
      return 420;
    default:
      return 0;
  }
}

const app = initializeApp(firebaseConfig);
const auth = getAuth(app);
const db = getDatabase(app);

const telemetryRef = ref(db, `devices/${deviceId}/telemetry`);
const isOnlineRef = ref(db, `devices/${deviceId}/telemetry/isOnline`);
const desiredConfigRef = ref(db, `devices/${deviceId}/desired_config`);
const reportedStateRef = ref(db, `devices/${deviceId}/reported_state`);
const manualFeedRef = ref(db, `devices/${deviceId}/commands/manualFeed`);
const manualWaterRef = ref(db, `devices/${deviceId}/commands/manualWater`);
const silenceAlarmRef = ref(db, `devices/${deviceId}/commands/silenceAlarm`);
const logsRef = ref(db, `devices/${deviceId}/logs`);
const connectedRef = ref(db, '.info/connected');

let heartbeatTimer = null;
let configSyncTimer = null;
let manualFeedTimer = null;
let queuedManualFeed = null;
let isShuttingDown = false;

function formatLocalRtcIso(date = new Date()) {
  const pad = (n) => String(n).padStart(2, '0');
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}T${pad(date.getHours())}:${pad(date.getMinutes())}:${pad(date.getSeconds())}`;
}

function parseSchedules(raw) {
  if (Array.isArray(raw)) {
    return raw.filter((item) => item && typeof item === 'object');
  }
  if (raw && typeof raw === 'object') {
    return Object.entries(raw)
      .sort(([a], [b]) => {
        const aNum = Number.parseInt(a, 10);
        const bNum = Number.parseInt(b, 10);
        if (!Number.isNaN(aNum) && !Number.isNaN(bNum)) {
          return aNum - bNum;
        }
        return a.localeCompare(b);
      })
      .map(([, value]) => value)
      .filter((item) => item && typeof item === 'object');
  }
  return [];
}

function formatSlotSummary(schedules) {
  if (schedules.length === 0) {
    return '(none)';
  }
  return schedules
    .map((slot) => {
      const hh = String(slot.hour ?? '?').padStart(2, '0');
      const mm = String(slot.minute ?? '?').padStart(2, '0');
      const flag = slot.enabled === false ? 'off' : 'on';
      return `${hh}:${mm}(${flag})`;
    })
    .join(', ');
}

function validateDesiredConfig(config, schedules) {
  const warnings = [];
  if (
    schedules.length < MIN_SCHEDULE_SLOTS ||
    schedules.length > MAX_SCHEDULE_SLOTS
  ) {
    warnings.push(
      `schedules count ${schedules.length} out of range (${MIN_SCHEDULE_SLOTS}..${MAX_SCHEDULE_SLOTS})`,
    );
  }

  const seenTimes = new Set();
  for (const slot of schedules) {
    const hour = slot.hour;
    const minute = slot.minute;
    if (
      typeof hour !== 'number' ||
      !Number.isInteger(hour) ||
      hour < 0 ||
      hour > 23 ||
      typeof minute !== 'number' ||
      !Number.isInteger(minute) ||
      minute < 0 ||
      minute > 59
    ) {
      warnings.push(`invalid schedule time in slot ${slot.id ?? '(no id)'}`);
      continue;
    }
    const key = `${hour}:${minute}`;
    if (seenTimes.has(key)) {
      warnings.push(`duplicate schedule time ${key}`);
    }
    seenTimes.add(key);
  }

  if (
    typeof config.portionSteps !== 'number' ||
    !Number.isFinite(config.portionSteps) ||
    config.portionSteps < MIN_PORTION_STEPS ||
    config.portionSteps > MAX_PORTION_STEPS
  ) {
    warnings.push(
      `portionSteps=${config.portionSteps} out of range (${MIN_PORTION_STEPS}..${MAX_PORTION_STEPS})`,
    );
  }

  if (typeof config.autoWaterEnabled !== 'boolean') {
    warnings.push(`autoWaterEnabled=${config.autoWaterEnabled} is not boolean`);
  }

  return warnings;
}

function startConfigListener() {
  onValue(desiredConfigRef, (snapshot) => {
    if (isShuttingDown) {
      return;
    }
    const config = snapshot.val();
    if (!config || typeof config !== 'object') {
      console.log(`[${new Date().toISOString()}] (config) desired_config is empty`);
      return;
    }

    const updatedAt = config.updatedAt;
    if (typeof updatedAt !== 'number' || !Number.isFinite(updatedAt) || updatedAt <= 0) {
      console.warn(
        `[${new Date().toISOString()}] (config) Ignoring desired_config without valid updatedAt:`,
        updatedAt,
      );
      return;
    }

    const schedules = parseSchedules(config.schedules);
    const warnings = validateDesiredConfig(config, schedules);

    console.log(
      `[${new Date().toISOString()}] (config) received updatedAt=${updatedAt} portionSteps=${config.portionSteps} autoWaterEnabled=${config.autoWaterEnabled} schedules=[${formatSlotSummary(schedules)}]`,
    );
    for (const warning of warnings) {
      console.warn(`[${new Date().toISOString()}] (config:warn) ${warning}`);
    }

    if (configSyncTimer) {
      clearTimeout(configSyncTimer);
      configSyncTimer = null;
    }

    configSyncTimer = setTimeout(async () => {
      configSyncTimer = null;
      if (isShuttingDown) {
        return;
      }
      const rtcTimeIso = formatLocalRtcIso(new Date());
      try {
        await update(reportedStateRef, {
          configSyncedAt: updatedAt,
          rtcTimeIso,
        });
        state.configSyncedAt = updatedAt;
        state.syncedConfig = {
          schedules,
          portionSteps: config.portionSteps,
          autoWaterEnabled: config.autoWaterEnabled,
          updatedAt,
        };
        console.log(
          `[${new Date().toISOString()}] (config:synced) wrote reported_state/configSyncedAt=${updatedAt} rtcTimeIso=${rtcTimeIso}`,
        );

        // Two-step water FAULT recovery: autoWaterEnabled=false (synced) -> autoWaterEnabled=true (synced).
        if (state.waterState === 'FAULT') {
          if (config.autoWaterEnabled === false) {
            state.waterFaultResetSynced = true;
            console.log(
              `[${new Date().toISOString()}] (water:fault-reset) Acknowledged autoWaterEnabled=false while in FAULT; awaiting autoWaterEnabled=true to resume.`,
            );
          } else if (
            config.autoWaterEnabled === true &&
            state.waterFaultResetSynced
          ) {
            state.waterFaultResetSynced = false;
            state.waterState = 'OK';
            console.log(
              `[${new Date().toISOString()}] (water:fault-recovered) Cleared FAULT -> OK after off->sync->on handshake.`,
            );
            await publishTelemetry('config:water-resume');
            await push(logsRef, {
              type: 'WATER_REFILLED',
              message: 'Auto refill resumed — water bowl OK',
              timestamp: serverTimestamp(),
            });
          }
        } else {
          state.waterFaultResetSynced = false;
        }
      } catch (err) {
        console.error(
          `[${new Date().toISOString()}] Failed to acknowledge desired_config:`,
          err.message || err,
        );
      }
    }, configSyncDelayMs);
  });
}

async function publishTelemetry(reason = 'heartbeat') {
  if (isShuttingDown) {
    return;
  }
  const payload = {
    isOnline: true,
    lastSeenAt: serverTimestamp(),
    foodLevelPct: state.foodLevelPct,
    foodDistanceCm: estimateFoodDistanceCm(state.foodLevelPct),
    waterState: state.waterState,
    waterRawAdc: estimateWaterRawAdc(state.waterState),
    tiltAlertActive: state.tiltAlertActive,
    buzzerActive: state.buzzerActive,
  };

  try {
    await update(telemetryRef, payload);
    console.log(
      `[${new Date().toISOString()}] (${reason}) food=${state.foodLevelPct}% water=${state.waterState} tilt=${state.tiltAlertActive} buzzer=${state.buzzerActive}`,
    );
  } catch (err) {
    console.error(`[${new Date().toISOString()}] Telemetry write failed:`, err.message || err);
  }
}

async function handleManualFeedCommand(command) {
  if (isShuttingDown || !command || typeof command !== 'object') {
    return;
  }

  const commandId = typeof command.commandId === 'string' ? command.commandId.trim() : '';
  const type = typeof command.type === 'string' ? command.type.trim().toUpperCase() : '';
  const createdAt = command.createdAt;

  if (!commandId || type !== 'MANUAL_FEED') {
    return;
  }
  if (typeof createdAt !== 'number' || !Number.isFinite(createdAt) || createdAt <= 0) {
    console.warn(
      `[${new Date().toISOString()}] (cmd:manualFeed) Ignoring command ${commandId} without valid createdAt:`,
      createdAt,
    );
    return;
  }

  if (commandId === state.lastHandledManualFeedId) {
    return;
  }

  const ageMs = Date.now() - createdAt;
  if (ageMs > COMMAND_EXPIRY_MS) {
    state.lastHandledManualFeedId = commandId;
    const rtcTimeIso = formatLocalRtcIso(new Date());
    const lastCommand = { commandId, status: 'EXPIRED' };
    console.log(
      `[${new Date().toISOString()}] (cmd:manualFeed) EXPIRED commandId=${commandId} (age=${Math.round(ageMs / 1000)}s > 30s)`,
    );
    try {
      await update(reportedStateRef, {
        lastCommand,
        rtcTimeIso,
      });
      state.lastCommand = lastCommand;
    } catch (err) {
      console.error(
        `[${new Date().toISOString()}] Failed to report EXPIRED command:`,
        err.message || err,
      );
    }
    return;
  }

  if (state.motorBusy) {
    queuedManualFeed = command;
    console.log(
      `[${new Date().toISOString()}] (cmd:manualFeed) motorBusy=true — queued commandId=${commandId}`,
    );
    return;
  }

  state.lastHandledManualFeedId = commandId;
  state.motorBusy = true;

  const portionSteps = state.syncedConfig?.portionSteps ?? STEPS_PER_ROTATION;
  const rotations = Math.max(
    1,
    Math.min(5, Math.round(portionSteps / STEPS_PER_ROTATION)),
  );

  console.log(
    `[${new Date().toISOString()}] (cmd:manualFeed) Executing commandId=${commandId} (${rotations} ${rotations === 1 ? 'portion' : 'portions'}, ${feedDurationMs}ms)...`,
  );

  try {
    await update(reportedStateRef, {
      motorBusy: true,
      rtcTimeIso: formatLocalRtcIso(new Date()),
    });
  } catch (err) {
    state.motorBusy = false;
    console.error(
      `[${new Date().toISOString()}] Failed to set motorBusy=true:`,
      err.message || err,
    );
    return;
  }

  manualFeedTimer = setTimeout(async () => {
    manualFeedTimer = null;
    if (isShuttingDown) {
      return;
    }

    const rtcTimeIso = formatLocalRtcIso(new Date());
    const lastCommand = { commandId, status: 'EXECUTED' };

    try {
      state.motorBusy = false;
      await update(reportedStateRef, {
        motorBusy: false,
        lastCommand,
        rtcTimeIso,
      });
      state.lastCommand = lastCommand;

      const unit = rotations === 1 ? 'portion' : 'portions';
      await push(logsRef, {
        type: 'FEED_MANUAL',
        message: `Manual feed dispensed (${rotations} ${unit})`,
        timestamp: serverTimestamp(),
      });

      state.foodLevelPct = clampPct(state.foodLevelPct - rotations * 2);
      await publishTelemetry('cmd:manualFeed');

      console.log(
        `[${new Date().toISOString()}] (cmd:manualFeed) EXECUTED commandId=${commandId} and logged FEED_MANUAL`,
      );
    } catch (err) {
      state.motorBusy = false;
      console.error(
        `[${new Date().toISOString()}] Failed to finalize manualFeed:`,
        err.message || err,
      );
    }

    if (queuedManualFeed) {
      const next = queuedManualFeed;
      queuedManualFeed = null;
      void handleManualFeedCommand(next);
    }
  }, feedDurationMs);
}

function startManualFeedListener() {
  onValue(manualFeedRef, (snapshot) => {
    if (isShuttingDown) {
      return;
    }
    const command = snapshot.val();
    if (!command || typeof command !== 'object') {
      return;
    }
    void handleManualFeedCommand(command);
  });
}

async function handleSilenceAlarmCommand(command) {
  if (isShuttingDown || !command || typeof command !== 'object') {
    return;
  }

  const commandId = typeof command.commandId === 'string' ? command.commandId.trim() : '';
  const type = typeof command.type === 'string' ? command.type.trim().toUpperCase() : '';
  const createdAt = command.createdAt;

  if (!commandId || type !== 'SILENCE_ALARM') {
    return;
  }
  if (typeof createdAt !== 'number' || !Number.isFinite(createdAt) || createdAt <= 0) {
    console.warn(
      `[${new Date().toISOString()}] (cmd:silenceAlarm) Ignoring command ${commandId} without valid createdAt:`,
      createdAt,
    );
    return;
  }

  if (commandId === state.lastHandledSilenceAlarmId) {
    return;
  }

  const ageMs = Date.now() - createdAt;
  const rtcTimeIso = formatLocalRtcIso(new Date());
  if (ageMs > COMMAND_EXPIRY_MS) {
    state.lastHandledSilenceAlarmId = commandId;
    const lastCommand = { commandId, status: 'EXPIRED' };
    console.log(
      `[${new Date().toISOString()}] (cmd:silenceAlarm) EXPIRED commandId=${commandId} (age=${Math.round(ageMs / 1000)}s > 30s)`,
    );
    try {
      await update(reportedStateRef, {
        lastCommand,
        rtcTimeIso,
      });
      state.lastCommand = lastCommand;
    } catch (err) {
      console.error(
        `[${new Date().toISOString()}] Failed to report EXPIRED silenceAlarm:`,
        err.message || err,
      );
    }
    return;
  }

  state.lastHandledSilenceAlarmId = commandId;
  state.buzzerActive = false;
  const lastCommand = { commandId, status: 'EXECUTED' };

  try {
    await publishTelemetry('cmd:silenceAlarm');
    await update(reportedStateRef, {
      lastCommand,
      rtcTimeIso,
    });
    state.lastCommand = lastCommand;
    console.log(
      `[${new Date().toISOString()}] (cmd:silenceAlarm) EXECUTED commandId=${commandId} — buzzer silenced`,
    );
  } catch (err) {
    console.error(
      `[${new Date().toISOString()}] Failed to execute silenceAlarm:`,
      err.message || err,
    );
  }
}

function startSilenceAlarmListener() {
  onValue(silenceAlarmRef, (snapshot) => {
    if (isShuttingDown) {
      return;
    }
    const command = snapshot.val();
    if (!command || typeof command !== 'object') {
      return;
    }
    void handleSilenceAlarmCommand(command);
  });
}

// Manual refill: opens the valve only when LOW and the motor is free; with an
// OK/FAULT bowl it reports EXECUTED without moving anything.
async function handleManualWaterCommand(command) {
  if (isShuttingDown || !command || typeof command !== 'object') {
    return;
  }
  const commandId = typeof command.commandId === 'string' ? command.commandId.trim() : '';
  const createdAt = command.createdAt;
  if (!commandId || command.type !== 'MANUAL_WATER' || commandId === state.lastHandledManualWaterId) {
    return;
  }
  if (typeof createdAt !== 'number' || !Number.isFinite(createdAt) || createdAt <= 0) {
    return;
  }
  state.lastHandledManualWaterId = commandId;
  const report = async (status) => {
    const lastCommand = { commandId, status };
    await update(reportedStateRef, { lastCommand, rtcTimeIso: formatLocalRtcIso(new Date()) });
    state.lastCommand = lastCommand;
    console.log(`[${new Date().toISOString()}] (cmd:manualWater) ${status} commandId=${commandId} water=${state.waterState}`);
  };

  try {
    if (Date.now() - createdAt > COMMAND_EXPIRY_MS) {
      await report('EXPIRED');
      return;
    }
    if (state.waterState !== 'LOW' || state.motorBusy) {
      await report('EXECUTED');
      return;
    }

    state.motorBusy = true;
    state.waterState = 'REFILLING';
    await update(reportedStateRef, { motorBusy: true });
    await publishTelemetry('cmd:manualWater');
    await new Promise((resolve) => setTimeout(resolve, feedDurationMs));
    if (isShuttingDown) {
      return;
    }

    state.motorBusy = false;
    state.waterState = 'OK';
    await update(reportedStateRef, { motorBusy: false });
    await publishTelemetry('cmd:manualWater');
    await push(logsRef, {
      type: 'WATER_REFILLED',
      message: 'Manual refill — water bowl OK',
      timestamp: serverTimestamp(),
    });
    // lastCommand last, so the app reads the final waterState when it resolves.
    await report('EXECUTED');
  } catch (err) {
    state.motorBusy = false;
    console.error(`[${new Date().toISOString()}] Failed manualWater:`, err.message || err);
  }
}

function startManualWaterListener() {
  onValue(manualWaterRef, (snapshot) => {
    if (!isShuttingDown) {
      void handleManualWaterCommand(snapshot.val());
    }
  });
}

function startHeartbeat() {
  if (heartbeatTimer) {
    clearInterval(heartbeatTimer);
  }
  heartbeatTimer = setInterval(() => {
    if (!state.heartbeatPaused) {
      void publishTelemetry('heartbeat');
    }
  }, heartbeatMs);
}

function printHelp() {
  console.log('\nInteractive commands:');
  console.log('  food <0-100>                  Set foodLevelPct and publish');
  console.log('  water <OK|LOW|REFILLING|FAULT> Set waterState and publish');
  console.log('  tilt <on|off>                 Toggle tiltAlertActive (on enables buzzer)');
  console.log('  buzzer <on|off>               Toggle buzzerActive');
  console.log('  busy <on|off>                 Toggle reported_state/motorBusy (test lockout)');
  console.log('  pause | resume                Pause/resume 15s heartbeat (test 45s staleness)');
  console.log('  status                        Show current simulated state');
  console.log('  quit                          Mark offline and exit\n');
}

function startCli() {
  const rl = readline.createInterface({
    input: process.stdin,
    output: process.stdout,
    prompt: `${deviceId}> `,
  });

  rl.on('line', async (line) => {
    const trimmed = line.trim();
    if (!trimmed) {
      rl.prompt();
      return;
    }

    const [cmd, arg] = trimmed.split(/\s+/);
    switch (cmd.toLowerCase()) {
      case 'food': {
        const parsed = Number.parseInt(arg ?? '', 10);
        if (Number.isNaN(parsed)) {
          console.log('Usage: food <0-100>');
        } else {
          state.foodLevelPct = clampPct(parsed);
          await publishTelemetry('cmd:food');
        }
        break;
      }
      case 'water': {
        const next = (arg ?? '').toUpperCase();
        if (!VALID_WATER_STATES.has(next)) {
          console.log('Usage: water <OK|LOW|REFILLING|FAULT>');
        } else {
          const prev = state.waterState;
          state.waterState = next;
          if (next === 'FAULT') {
            state.waterFaultResetSynced = false;
          }
          await publishTelemetry('cmd:water');
          if (prev !== 'FAULT' && next === 'FAULT') {
            await push(logsRef, {
              type: 'ALERT_VALVE_TIMEOUT',
              message: 'Water refill timed out after 15 seconds',
              timestamp: serverTimestamp(),
            });
          } else if (prev !== 'OK' && next === 'OK') {
            await push(logsRef, {
              type: 'WATER_REFILLED',
              message: 'Water bowl refilled to OK',
              timestamp: serverTimestamp(),
            });
          }
        }
        break;
      }
      case 'tilt': {
        if (arg !== 'on' && arg !== 'off') {
          console.log('Usage: tilt <on|off>');
        } else {
          const prev = state.tiltAlertActive;
          state.tiltAlertActive = arg === 'on';
          if (state.tiltAlertActive) {
            state.buzzerActive = true;
          }
          await publishTelemetry('cmd:tilt');
          if (!prev && state.tiltAlertActive) {
            await push(logsRef, {
              type: 'ALERT_TILT',
              message: 'Feeder tilt detected — motors halted and buzzer active',
              timestamp: serverTimestamp(),
            });
          }
        }
        break;
      }
      case 'buzzer': {
        if (arg !== 'on' && arg !== 'off') {
          console.log('Usage: buzzer <on|off>');
        } else {
          state.buzzerActive = arg === 'on';
          await publishTelemetry('cmd:buzzer');
        }
        break;
      }
      case 'busy': {
        if (arg !== 'on' && arg !== 'off') {
          console.log('Usage: busy <on|off>');
        } else {
          state.motorBusy = arg === 'on';
          try {
            await update(reportedStateRef, {
              motorBusy: state.motorBusy,
              rtcTimeIso: formatLocalRtcIso(new Date()),
            });
            console.log(`Set reported_state/motorBusy = ${state.motorBusy}`);
          } catch (err) {
            console.error('Failed to update motorBusy:', err.message || err);
          }
        }
        break;
      }
      case 'pause':
        state.heartbeatPaused = true;
        console.log('Heartbeat paused (isOnline remains true to test 45s staleness).');
        break;
      case 'resume':
        state.heartbeatPaused = false;
        console.log('Heartbeat resumed.');
        await publishTelemetry('cmd:resume');
        break;
      case 'status':
        console.log({ deviceId, heartbeatMs, ...state });
        break;
      case 'help':
        printHelp();
        break;
      case 'quit':
      case 'exit':
        await shutdown('quit');
        return;
      default:
        console.log(`Unknown command "${cmd}". Type "help" for commands.`);
    }
    rl.prompt();
  });

  rl.on('close', () => {
    void shutdown('stdin-close');
  });

  printHelp();
  rl.prompt();
}

async function shutdown(signal) {
  if (isShuttingDown) {
    return;
  }
  isShuttingDown = true;
  console.log(`\nShutting down fake feeder (${signal})...`);

  if (heartbeatTimer) {
    clearInterval(heartbeatTimer);
    heartbeatTimer = null;
  }
  if (configSyncTimer) {
    clearTimeout(configSyncTimer);
    configSyncTimer = null;
  }
  if (manualFeedTimer) {
    clearTimeout(manualFeedTimer);
    manualFeedTimer = null;
  }

  try {
    if (state.motorBusy) {
      state.motorBusy = false;
      await update(reportedStateRef, { motorBusy: false });
    }
    await update(telemetryRef, { isOnline: false });
    goOffline(db);
  } catch (err) {
    console.error('Error marking device offline:', err.message || err);
  }

  process.exit(0);
}

process.on('SIGINT', () => {
  void shutdown('SIGINT');
});
process.on('SIGTERM', () => {
  void shutdown('SIGTERM');
});

async function main() {
  console.log(`Signing in device "${deviceId}" as ${deviceEmail}...`);
  const credential = await signInWithEmailAndPassword(
    auth,
    deviceEmail,
    devicePassword,
  );
  console.log(`Authenticated device UID: ${credential.user.uid}`);

  onValue(connectedRef, async (snapshot) => {
    if (snapshot.val() !== true || isShuttingDown) {
      return;
    }
    try {
      await onDisconnect(isOnlineRef).set(false);
      console.log('RTDB connected — registered onDisconnect(isOnline = false).');
      if (!state.heartbeatPaused) {
        await publishTelemetry('connected');
      }
    } catch (err) {
      console.error('Failed to register onDisconnect:', err.message || err);
    }
  });

  try {
    const existingReported = await get(reportedStateRef);
    const existingLastId = existingReported.val()?.lastCommand?.commandId;
    if (typeof existingLastId === 'string' && existingLastId.trim()) {
      state.lastHandledManualFeedId = existingLastId.trim();
      state.lastHandledSilenceAlarmId = existingLastId.trim();
      state.lastHandledManualWaterId = existingLastId.trim();
      console.log(
        `Hydrated lastHandledCommandId=${existingLastId.trim()} from reported_state.`,
      );
    }
  } catch (err) {
    console.warn(
      'Could not read initial reported_state (continuing cleanly):',
      err.message || err,
    );
  }

  startConfigListener();
  startManualFeedListener();
  startSilenceAlarmListener();
  startManualWaterListener();
  startHeartbeat();
  startCli();
}

main().catch((err) => {
  console.error('Fake feeder failed to start:', err.message || err);
  process.exit(1);
});
