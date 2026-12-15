'use strict';

const { ALERT_COOLDOWN_MS, ANDROID_ALERT_CHANNEL_ID } = require('./config');

const STALE_TOKEN_ERROR_CODES = new Set([
  'messaging/registration-token-not-registered',
  'messaging/invalid-registration-token',
]);

/**
 * Atomically checks and updates `/alert_cooldowns/{deviceId}/{alertType}/lastAlertSentAt`
 * via an RTDB transaction so concurrent invocations cannot bypass the 15-minute
 * cooldown window.
 *
 * @param {string} deviceId
 * @param {string} alertType
 * @param {object} options
 * @param {object} options.db Firebase Admin RTDB instance
 * @param {number} [options.cooldownMs]
 * @param {number} [options.now]
 * @return {Promise<boolean>} true when alert is allowed to send
 */
async function shouldSendAlert(
  deviceId,
  alertType,
  { db, cooldownMs = ALERT_COOLDOWN_MS, now = Date.now() } = {},
) {
  const cooldownRef = db.ref(
    `alert_cooldowns/${deviceId}/${alertType}/lastAlertSentAt`,
  );

  const result = await cooldownRef.transaction((current) => {
    if (
      typeof current === 'number' &&
      Number.isFinite(current) &&
      now - current < cooldownMs
    ) {
      // Abort transaction without modifying timestamp — still within cooldown.
      return;
    }
    return now;
  });

  return result.committed === true;
}

/**
 * Looks up the owning user's FCM token by querying `/users` indexed on
 * `boundDeviceId`. Returns `{ uid, token }` or `null` if no non-empty token
 * is registered (e.g., user signed out).
 *
 * @param {string} deviceId
 * @param {object} options
 * @param {object} options.db Firebase Admin RTDB instance
 * @return {Promise<{ uid: string, token: string } | null>}
 */
async function getOwnerFcmToken(deviceId, { db } = {}) {
  const snapshot = await db
    .ref('users')
    .orderByChild('boundDeviceId')
    .equalTo(deviceId)
    .limitToFirst(1)
    .once('value');

  if (!snapshot.exists()) {
    return null;
  }

  const users = snapshot.val();
  if (!users || typeof users !== 'object') {
    return null;
  }

  const [uid, profile] = Object.entries(users)[0] || [];
  if (!uid || !profile || typeof profile !== 'object') {
    return null;
  }

  const token = typeof profile.fcmToken === 'string' ? profile.fcmToken.trim() : '';
  if (!token) {
    return null;
  }

  return { uid, token };
}

/**
 * Reusable FCM delivery pipeline shared by `LOW_FOOD`, `TILT`, and `WATER_FAULT`
 * RTDB triggers.
 *
 * 1. Looks up the device owner's `fcmToken` (exits quietly if signed out / empty).
 * 2. Enforces the atomic 15-minute per-device, per-alert-type cooldown.
 * 3. Sends a high-priority Android FCM notification carrying `data: { route, alertType, deviceId }`.
 * 4. Clears stale/unregistered tokens cleanly if FCM rejects the token.
 *
 * @param {object} params
 * @return {Promise<{ sent: boolean, reason: string, messageId?: string }>}
 */
async function sendDeviceAlert({
  deviceId,
  alertType,
  title,
  body,
  route = 'home',
  cooldownMs = ALERT_COOLDOWN_MS,
  db,
  messaging,
  now = Date.now(),
  logger = console,
}) {
  const owner = await getOwnerFcmToken(deviceId, { db });
  if (!owner) {
    logger.info(
      `[alert:${alertType}] Skipping ${deviceId}: no active owner fcmToken`,
    );
    return { sent: false, reason: 'no-token' };
  }

  const allowed = await shouldSendAlert(deviceId, alertType, {
    db,
    cooldownMs,
    now,
  });
  if (!allowed) {
    logger.info(
      `[alert:${alertType}] Skipping ${deviceId}: within ${Math.round(cooldownMs / 60000)}m cooldown`,
    );
    return { sent: false, reason: 'cooldown' };
  }

  const message = {
    token: owner.token,
    notification: {
      title,
      body,
    },
    data: {
      route: String(route),
      alertType: String(alertType),
      deviceId: String(deviceId),
    },
    android: {
      priority: 'high',
      notification: {
        channelId: ANDROID_ALERT_CHANNEL_ID,
        priority: 'high',
      },
    },
  };

  try {
    const messageId = await messaging.send(message);
    logger.info(
      `[alert:${alertType}] Sent notification to ${deviceId} (uid=${owner.uid}, messageId=${messageId})`,
    );
    return { sent: true, reason: 'sent', messageId };
  } catch (error) {
    const code = error?.code || error?.errorInfo?.code;
    if (code && STALE_TOKEN_ERROR_CODES.has(code)) {
      logger.warn(
        `[alert:${alertType}] Clearing stale fcmToken for uid=${owner.uid} (${code})`,
      );
      try {
        await db.ref(`users/${owner.uid}/fcmToken`).set('');
      } catch (clearError) {
        logger.error(
          `[alert:${alertType}] Failed to clear stale fcmToken:`,
          clearError,
        );
      }
      return { sent: false, reason: 'stale-token' };
    }
    throw error;
  }
}

module.exports = {
  shouldSendAlert,
  getOwnerFcmToken,
  sendDeviceAlert,
};
