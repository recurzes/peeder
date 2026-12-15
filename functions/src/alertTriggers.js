'use strict';

const { LOW_FOOD_THRESHOLD_PCT } = require('./config');

/**
 * Edge trigger for `/devices/{deviceId}/telemetry/foodLevelPct`:
 * fires only when `(before == null || before >= 15) && after < 15`.
 *
 * @param {unknown} before
 * @param {unknown} after
 * @return {boolean}
 */
function shouldTriggerLowFood(before, after) {
  if (typeof after !== 'number' || !Number.isFinite(after)) {
    return false;
  }
  if (after >= LOW_FOOD_THRESHOLD_PCT) {
    return false;
  }
  if (before === null || before === undefined) {
    return true;
  }
  return (
    typeof before === 'number' &&
    Number.isFinite(before) &&
    before >= LOW_FOOD_THRESHOLD_PCT
  );
}

/**
 * Edge trigger for `/devices/{deviceId}/telemetry/tiltAlertActive`:
 * fires only when `before !== true && after === true`.
 *
 * @param {unknown} before
 * @param {unknown} after
 * @return {boolean}
 */
function shouldTriggerTilt(before, after) {
  return before !== true && after === true;
}

/**
 * Normalizes a raw `waterState` string for safe comparison.
 *
 * @param {unknown} raw
 * @return {string | null}
 */
function normalizeWaterState(raw) {
  if (typeof raw !== 'string') {
    return null;
  }
  const trimmed = raw.trim().toUpperCase();
  return trimmed.length > 0 ? trimmed : null;
}

/**
 * Edge trigger for `/devices/{deviceId}/telemetry/waterState`:
 * fires only when `before !== "FAULT" && after === "FAULT"`.
 *
 * @param {unknown} before
 * @param {unknown} after
 * @return {boolean}
 */
function shouldTriggerWaterFault(before, after) {
  return (
    normalizeWaterState(before) !== 'FAULT' &&
    normalizeWaterState(after) === 'FAULT'
  );
}

module.exports = {
  shouldTriggerLowFood,
  shouldTriggerTilt,
  shouldTriggerWaterFault,
};
