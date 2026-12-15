'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');

const { ALERT_COOLDOWN_MS, ALERT_TYPES } = require('../src/config');
const {
  shouldTriggerLowFood,
  shouldTriggerTilt,
  shouldTriggerWaterFault,
} = require('../src/alertTriggers');
const {
  shouldSendAlert,
  getOwnerFcmToken,
  sendDeviceAlert,
} = require('../src/alertService');

function createFakeDb({ users = {}, cooldowns = {} } = {}) {
  const userStore = structuredClone(users);
  const cooldownStore = structuredClone(cooldowns);

  return {
    userStore,
    cooldownStore,
    ref(path) {
      if (path === 'users') {
        return {
          orderByChild(field) {
            return {
              equalTo(expected) {
                return {
                  limitToFirst() {
                    return {
                      async once() {
                        const matched = {};
                        for (const [uid, data] of Object.entries(userStore)) {
                          if (data && data[field] === expected) {
                            matched[uid] = data;
                            break;
                          }
                        }
                        const hasMatch = Object.keys(matched).length > 0;
                        return {
                          exists: () => hasMatch,
                          val: () => (hasMatch ? matched : null),
                        };
                      },
                    };
                  },
                };
              },
            };
          },
        };
      }

      const userTokenMatch = /^users\/([^/]+)\/fcmToken$/.exec(path);
      if (userTokenMatch) {
        const uid = userTokenMatch[1];
        return {
          async set(value) {
            if (!userStore[uid]) {
              userStore[uid] = {};
            }
            userStore[uid].fcmToken = value;
          },
        };
      }

      const cooldownMatch =
        /^alert_cooldowns\/([^/]+)\/([^/]+)\/lastAlertSentAt$/.exec(path);
      if (cooldownMatch) {
        const key = `${cooldownMatch[1]}:${cooldownMatch[2]}`;
        return {
          async transaction(updater) {
            const current = cooldownStore[key] ?? null;
            const next = updater(current);
            if (next === undefined) {
              return { committed: false, snapshot: { val: () => current } };
            }
            cooldownStore[key] = next;
            return { committed: true, snapshot: { val: () => next } };
          },
        };
      }

      throw new Error(`Unexpected RTDB ref path in fake db: ${path}`);
    },
  };
}

const silentLogger = {
  info() {},
  warn() {},
  error() {},
};

test('shouldTriggerLowFood fires strictly on crossing below 15%', () => {
  assert.equal(shouldTriggerLowFood(20, 14), true);
  assert.equal(shouldTriggerLowFood(15, 14), true);
  assert.equal(shouldTriggerLowFood(null, 10), true);
  assert.equal(shouldTriggerLowFood(undefined, 0), true);

  // Staying low, staying healthy, or recovering should not re-trigger.
  assert.equal(shouldTriggerLowFood(14, 13), false);
  assert.equal(shouldTriggerLowFood(14, 14), false);
  assert.equal(shouldTriggerLowFood(20, 15), false);
  assert.equal(shouldTriggerLowFood(10, 80), false);
  assert.equal(shouldTriggerLowFood(20, null), false);
});

test('shouldTriggerTilt fires strictly on transition into true', () => {
  assert.equal(shouldTriggerTilt(false, true), true);
  assert.equal(shouldTriggerTilt(null, true), true);
  assert.equal(shouldTriggerTilt(undefined, true), true);

  assert.equal(shouldTriggerTilt(true, true), false);
  assert.equal(shouldTriggerTilt(true, false), false);
  assert.equal(shouldTriggerTilt(false, false), false);
});

test('shouldTriggerWaterFault fires strictly on transition into FAULT', () => {
  assert.equal(shouldTriggerWaterFault('OK', 'FAULT'), true);
  assert.equal(shouldTriggerWaterFault('REFILLING', 'FAULT'), true);
  assert.equal(shouldTriggerWaterFault(null, 'fault'), true);

  assert.equal(shouldTriggerWaterFault('FAULT', 'FAULT'), false);
  assert.equal(shouldTriggerWaterFault('FAULT', 'OK'), false);
  assert.equal(shouldTriggerWaterFault('LOW', 'REFILLING'), false);
});

test('getOwnerFcmToken resolves bound owner token and skips empty tokens', async () => {
  const db = createFakeDb({
    users: {
      'owner-1': { boundDeviceId: 'feeder-001', fcmToken: 'tok-abc' },
      'owner-2': { boundDeviceId: 'feeder-002', fcmToken: '' },
    },
  });

  assert.deepEqual(await getOwnerFcmToken('feeder-001', { db }), {
    uid: 'owner-1',
    token: 'tok-abc',
  });
  assert.equal(await getOwnerFcmToken('feeder-002', { db }), null);
  assert.equal(await getOwnerFcmToken('feeder-999', { db }), null);
});

test('shouldSendAlert enforces 15-minute cooldown independently per alert type', async () => {
  const db = createFakeDb();
  const t0 = 1_734_150_000_000;

  // First LOW_FOOD sends.
  assert.equal(
    await shouldSendAlert('feeder-001', ALERT_TYPES.LOW_FOOD, { db, now: t0 }),
    true,
  );
  // 5 minutes later -> blocked.
  assert.equal(
    await shouldSendAlert('feeder-001', ALERT_TYPES.LOW_FOOD, {
      db,
      now: t0 + 5 * 60 * 1000,
    }),
    false,
  );
  // Independent TILT alert at +5m -> allowed.
  assert.equal(
    await shouldSendAlert('feeder-001', ALERT_TYPES.TILT, {
      db,
      now: t0 + 5 * 60 * 1000,
    }),
    true,
  );
  // Exactly 15 minutes after t0 -> LOW_FOOD allowed again.
  assert.equal(
    await shouldSendAlert('feeder-001', ALERT_TYPES.LOW_FOOD, {
      db,
      now: t0 + ALERT_COOLDOWN_MS,
    }),
    true,
  );
});

test('sendDeviceAlert sends high-priority FCM payload, enforces cooldown, and clears stale tokens', async () => {
  const db = createFakeDb({
    users: {
      'owner-1': { boundDeviceId: 'feeder-001', fcmToken: 'tok-valid' },
      'owner-signed-out': { boundDeviceId: 'feeder-002', fcmToken: '' },
    },
  });
  const sentMessages = [];
  const messaging = {
    async send(msg) {
      sentMessages.push(msg);
      return `msg-${sentMessages.length}`;
    },
  };

  const t0 = 1_734_150_000_000;

  // 1. Valid alert sends high-priority payload.
  const first = await sendDeviceAlert({
    deviceId: 'feeder-001',
    alertType: ALERT_TYPES.LOW_FOOD,
    title: 'Low Food Alert',
    body: 'Feeder hopper is at 14% — time to refill!',
    route: 'home',
    db,
    messaging,
    now: t0,
    logger: silentLogger,
  });
  assert.equal(first.sent, true);
  assert.equal(sentMessages.length, 1);
  assert.equal(sentMessages[0].token, 'tok-valid');
  assert.equal(sentMessages[0].android.priority, 'high');
  assert.deepEqual(sentMessages[0].data, {
    route: 'home',
    alertType: 'LOW_FOOD',
    deviceId: 'feeder-001',
  });

  // 2. Duplicate within 15 minutes is suppressed.
  const duplicate = await sendDeviceAlert({
    deviceId: 'feeder-001',
    alertType: ALERT_TYPES.LOW_FOOD,
    title: 'Low Food Alert',
    body: 'Still low',
    route: 'home',
    db,
    messaging,
    now: t0 + 60_000,
    logger: silentLogger,
  });
  assert.deepEqual(duplicate, { sent: false, reason: 'cooldown' });
  assert.equal(sentMessages.length, 1);

  // 3. Signed-out user (empty fcmToken) exits quietly without sending.
  const signedOut = await sendDeviceAlert({
    deviceId: 'feeder-002',
    alertType: ALERT_TYPES.TILT,
    title: 'Feeder Tipped Over!',
    body: 'Tilt sensor triggered.',
    route: 'home',
    db,
    messaging,
    now: t0,
    logger: silentLogger,
  });
  assert.deepEqual(signedOut, { sent: false, reason: 'no-token' });
  assert.equal(sentMessages.length, 1);

  // 4. Stale/unregistered FCM token is cleared automatically.
  const staleMessaging = {
    async send() {
      const err = new Error('Token not registered');
      err.code = 'messaging/registration-token-not-registered';
      throw err;
    },
  };
  const staleResult = await sendDeviceAlert({
    deviceId: 'feeder-001',
    alertType: ALERT_TYPES.WATER_FAULT,
    title: 'Water Refill Fault',
    body: 'Timeout',
    route: 'home',
    db,
    messaging: staleMessaging,
    now: t0,
    logger: silentLogger,
  });
  assert.deepEqual(staleResult, { sent: false, reason: 'stale-token' });
  assert.equal(db.userStore['owner-1'].fcmToken, '');
});
