import 'dotenv/config';
import readline from 'node:readline';
import { initializeApp } from 'firebase/app';
import { getAuth, signInWithEmailAndPassword } from 'firebase/auth';
import {
  getDatabase,
  goOffline,
  onDisconnect,
  onValue,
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
  configSyncedAt: null,
  syncedConfig: null,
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
const connectedRef = ref(db, '.info/connected');

let heartbeatTimer = null;
let configSyncTimer = null;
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
          state.waterState = next;
          await publishTelemetry('cmd:water');
        }
        break;
      }
      case 'tilt': {
        if (arg !== 'on' && arg !== 'off') {
          console.log('Usage: tilt <on|off>');
        } else {
          state.tiltAlertActive = arg === 'on';
          if (state.tiltAlertActive) {
            state.buzzerActive = true;
          }
          await publishTelemetry('cmd:tilt');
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

  try {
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

  startConfigListener();
  startHeartbeat();
  startCli();
}

main().catch((err) => {
  console.error('Fake feeder failed to start:', err.message || err);
  process.exit(1);
});
