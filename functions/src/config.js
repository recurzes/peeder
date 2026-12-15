'use strict';

/**
 * Shared Cloud Functions configuration aligned with `docs/rtdb-contract.md`
 * and `docs/firebase-setup.md`.
 *
 * CRITICAL: `RTDB_REGION` MUST match your Firebase Realtime Database instance
 * region (default `asia-southeast1`). Override via `PEEDER_RTDB_REGION` (and
 * optionally `PEEDER_RTDB_INSTANCE` for non-default instances) before deploy.
 */
const RTDB_REGION = (process.env.PEEDER_RTDB_REGION || 'asia-southeast1').trim();
const RTDB_INSTANCE = process.env.PEEDER_RTDB_INSTANCE?.trim() || undefined;

const ALERT_COOLDOWN_MS = 15 * 60 * 1000; // 15 minutes (900,000 ms)
const LOW_FOOD_THRESHOLD_PCT = 15;
const ANDROID_ALERT_CHANNEL_ID = 'peeder_alerts';

const ALERT_TYPES = Object.freeze({
  LOW_FOOD: 'LOW_FOOD',
  TILT: 'TILT',
  WATER_FAULT: 'WATER_FAULT',
});

/**
 * Builds regional trigger options for `firebase-functions/v2/database`.
 *
 * @param {string} refPath RTDB trigger path pattern
 * @return {object}
 */
function buildTriggerOptions(refPath) {
  const options = {
    ref: refPath,
    region: RTDB_REGION,
  };
  if (RTDB_INSTANCE) {
    options.instance = RTDB_INSTANCE;
  }
  return options;
}

module.exports = {
  RTDB_REGION,
  RTDB_INSTANCE,
  ALERT_COOLDOWN_MS,
  LOW_FOOD_THRESHOLD_PCT,
  ANDROID_ALERT_CHANNEL_ID,
  ALERT_TYPES,
  buildTriggerOptions,
};
