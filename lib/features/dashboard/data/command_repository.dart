import 'dart:math';

import 'package:firebase_database/firebase_database.dart';

import '../../../core/constants/rtdb_paths.dart';

/// Generates a random RFC 4122 UUID v4 string used as a command idempotency key.
String generateCommandId([Random? random]) {
  final rng = random ?? Random.secure();
  final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
  // Version 4 (0100xxxx) and RFC 4122 variant (10xxxxxx).
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;

  String hex(int byte) => byte.toRadixString(16).padLeft(2, '0');
  final buffer = StringBuffer();
  for (var i = 0; i < 16; i++) {
    if (i == 4 || i == 6 || i == 8 || i == 10) {
      buffer.write('-');
    }
    buffer.write(hex(bytes[i]));
  }
  return buffer.toString();
}

/// Writes one-shot expiring remote commands to dedicated RTDB command channels
/// under `/devices/{deviceId}/commands/*` per `docs/rtdb-contract.md`.
class CommandRepository {
  CommandRepository(
    this._database, {
    String Function()? idGenerator,
  }) : _idGenerator = idGenerator ?? generateCommandId;

  static const String manualFeedType = 'MANUAL_FEED';
  static const String manualWaterType = 'MANUAL_WATER';
  static const String silenceAlarmType = 'SILENCE_ALARM';

  final FirebaseDatabase _database;
  final String Function() _idGenerator;

  /// Sends a one-shot `MANUAL_FEED` command to
  /// `/devices/{deviceId}/commands/manualFeed` with a unique `commandId` and
  /// server-generated `createdAt` (`ServerValue.timestamp`), returning the
  /// generated `commandId`.
  Future<String> sendManualFeed(String deviceId) async {
    final commandId = _idGenerator();
    final payload = <String, Object?>{
      'commandId': commandId,
      'type': manualFeedType,
      'createdAt': ServerValue.timestamp,
    };

    await _database.ref(RtdbPaths.manualFeedCommand(deviceId)).set(payload);
    return commandId;
  }

  /// Sends a one-shot `MANUAL_WATER` command to
  /// `/devices/{deviceId}/commands/manualWater`, returning the generated
  /// `commandId`.
  Future<String> sendManualWater(String deviceId) async {
    final commandId = _idGenerator();
    final payload = <String, Object?>{
      'commandId': commandId,
      'type': manualWaterType,
      'createdAt': ServerValue.timestamp,
    };

    await _database.ref(RtdbPaths.manualWaterCommand(deviceId)).set(payload);
    return commandId;
  }

  /// Sends a one-shot `SILENCE_ALARM` command to
  /// `/devices/{deviceId}/commands/silenceAlarm` with a unique `commandId` and
  /// server-generated `createdAt` (`ServerValue.timestamp`), returning the
  /// generated `commandId`.
  Future<String> sendSilenceAlarm(String deviceId) async {
    final commandId = _idGenerator();
    final payload = <String, Object?>{
      'commandId': commandId,
      'type': silenceAlarmType,
      'createdAt': ServerValue.timestamp,
    };

    await _database.ref(RtdbPaths.silenceAlarmCommand(deviceId)).set(payload);
    return commandId;
  }
}
