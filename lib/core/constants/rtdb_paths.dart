/// Canonical Firebase Realtime Database paths and domain bounds from
/// `docs/rtdb-contract.md`.
abstract final class RtdbPaths {
  // Top-level nodes
  static const String users = 'users';
  static const String devices = 'devices';
  static const String serverTimeOffset = '.info/serverTimeOffset';

  // User paths
  static String user(String uid) => '$users/$uid';
  static String userEmail(String uid) => '$users/$uid/email';
  static String userFcmToken(String uid) => '$users/$uid/fcmToken';
  static String userBoundDeviceId(String uid) => '$users/$uid/boundDeviceId';

  // Device paths
  static String device(String deviceId) => '$devices/$deviceId';
  static String deviceMeta(String deviceId) => '$devices/$deviceId/meta';
  static String desiredConfig(String deviceId) =>
      '$devices/$deviceId/desired_config';
  static String reportedState(String deviceId) =>
      '$devices/$deviceId/reported_state';
  static String manualFeedCommand(String deviceId) =>
      '$devices/$deviceId/commands/manualFeed';
  static String manualWaterCommand(String deviceId) =>
      '$devices/$deviceId/commands/manualWater';
  static String silenceAlarmCommand(String deviceId) =>
      '$devices/$deviceId/commands/silenceAlarm';
  static String telemetry(String deviceId) => '$devices/$deviceId/telemetry';
  static String logs(String deviceId) => '$devices/$deviceId/logs';
}

/// Hardware and protocol constants shared across Peeder V1 features.
abstract final class PeederLimits {
  static const int minScheduleSlots = 1;
  static const int maxScheduleSlots = 6;

  static const int minPortionRotations = 1;
  static const int maxPortionRotations = 5;
  static const int stepsPerRotation = 2048;

  static const int lowFoodThresholdPct = 15;
  static const int offlineThresholdMs = 45000;
  static const int commandExpirySec = 30;
  static const int feedNowLockoutTimeoutSec = 35;
  static const int historyLogLimit = 30;
}
