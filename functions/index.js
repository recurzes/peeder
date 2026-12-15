'use strict';

const admin = require('firebase-admin');
const logger = require('firebase-functions/logger');
const { onValueWritten } = require('firebase-functions/v2/database');

const { ALERT_TYPES, buildTriggerOptions } = require('./src/config');
const { sendDeviceAlert } = require('./src/alertService');
const {
  shouldTriggerLowFood,
  shouldTriggerTilt,
  shouldTriggerWaterFault,
} = require('./src/alertTriggers');

if (!admin.apps.length) {
  admin.initializeApp();
}

/**
 * 40 · Low Food Alert: fires when `/devices/{deviceId}/telemetry/foodLevelPct`
 * crosses from `>= 15` (or null) to `< 15`, guarded by a 15-minute cooldown.
 */
exports.onLowFoodAlert = onValueWritten(
  buildTriggerOptions('/devices/{deviceId}/telemetry/foodLevelPct'),
  async (event) => {
    const deviceId = event.params.deviceId;
    const before = event.data.before.val();
    const after = event.data.after.val();

    if (!shouldTriggerLowFood(before, after)) {
      return;
    }

    const roundedPct = Math.max(0, Math.round(after));
    await sendDeviceAlert({
      deviceId,
      alertType: ALERT_TYPES.LOW_FOOD,
      title: 'Low Food Alert',
      body: `Feeder hopper is at ${roundedPct}% — time to refill!`,
      route: 'home',
      db: admin.database(),
      messaging: admin.messaging(),
      logger,
    });
  },
);

/**
 * 41 · Tilt Alert: fires when `/devices/{deviceId}/telemetry/tiltAlertActive`
 * transitions to `true`, guarded by a 15-minute cooldown.
 */
exports.onTiltAlert = onValueWritten(
  buildTriggerOptions('/devices/{deviceId}/telemetry/tiltAlertActive'),
  async (event) => {
    const deviceId = event.params.deviceId;
    const before = event.data.before.val();
    const after = event.data.after.val();

    if (!shouldTriggerTilt(before, after)) {
      return;
    }

    await sendDeviceAlert({
      deviceId,
      alertType: ALERT_TYPES.TILT,
      title: 'Feeder Tipped Over!',
      body: 'Tilt sensor triggered. Check your feeder and silence the alarm.',
      route: 'home',
      db: admin.database(),
      messaging: admin.messaging(),
      logger,
    });
  },
);

/**
 * 42 · Water Refill Fault Alert: fires when `/devices/{deviceId}/telemetry/waterState`
 * transitions into `"FAULT"`, guarded by a 15-minute cooldown.
 */
exports.onWaterFaultAlert = onValueWritten(
  buildTriggerOptions('/devices/{deviceId}/telemetry/waterState'),
  async (event) => {
    const deviceId = event.params.deviceId;
    const before = event.data.before.val();
    const after = event.data.after.val();

    if (!shouldTriggerWaterFault(before, after)) {
      return;
    }

    await sendDeviceAlert({
      deviceId,
      alertType: ALERT_TYPES.WATER_FAULT,
      title: 'Water Refill Fault',
      body: 'Water refill timed out. Check the reservoir and sensor, then resume auto-refill in the app.',
      route: 'home',
      db: admin.database(),
      messaging: admin.messaging(),
      logger,
    });
  },
);
