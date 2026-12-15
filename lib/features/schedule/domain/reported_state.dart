import 'package:flutter/foundation.dart';

/// Execution status reported at `/devices/{deviceId}/reported_state/lastCommand/status`.
enum CommandStatus {
  executed('EXECUTED'),
  expired('EXPIRED'),
  unknown('UNKNOWN');

  const CommandStatus(this.wireValue);

  final String wireValue;

  /// Parses an RTDB `lastCommand/status` value defensively.
  static CommandStatus fromWire(Object? raw) {
    if (raw is! String) {
      return CommandStatus.unknown;
    }
    return switch (raw.trim().toUpperCase()) {
      'EXECUTED' => CommandStatus.executed,
      'EXPIRED' => CommandStatus.expired,
      _ => CommandStatus.unknown,
    };
  }
}

/// Outcome of the most recently processed remote command reported at
/// `/devices/{deviceId}/reported_state/lastCommand`.
@immutable
class LastCommandResult {
  const LastCommandResult({
    required this.commandId,
    required this.status,
  });

  static LastCommandResult? tryFromMap(Object? raw) {
    if (raw is! Map<Object?, Object?>) {
      return null;
    }
    final commandId = raw['commandId'] is String
        ? (raw['commandId'] as String).trim()
        : '';
    final status = CommandStatus.fromWire(raw['status']);
    if (commandId.isEmpty && status == CommandStatus.unknown) {
      return null;
    }
    return LastCommandResult(commandId: commandId, status: status);
  }

  final String commandId;
  final CommandStatus status;

  bool get isExecuted => status == CommandStatus.executed;
  bool get isExpired => status == CommandStatus.expired;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is LastCommandResult &&
        other.commandId == commandId &&
        other.status == status;
  }

  @override
  int get hashCode => Object.hash(commandId, status);
}

/// Device-authored acknowledgments and actuator state stored at
/// `/devices/{deviceId}/reported_state` per `docs/rtdb-contract.md`.
@immutable
class ReportedState {
  const ReportedState({
    this.configSyncedAt,
    this.rtcTimeIso,
    this.motorBusy = false,
    this.lastCommand,
  });

  factory ReportedState.fromMap(Map<Object?, Object?> map) {
    final rawSyncedAt = map['configSyncedAt'];
    final int? configSyncedAt = switch (rawSyncedAt) {
      final int v => v,
      final num v => v.round(),
      final String v => int.tryParse(v.trim()),
      _ => null,
    };
    final rawRtc = map['rtcTimeIso'];
    final rtcTimeIso = rawRtc is String && rawRtc.trim().isNotEmpty
        ? rawRtc.trim()
        : null;
    final motorBusy = map['motorBusy'] is bool
        ? map['motorBusy'] as bool
        : false;
    final lastCommand = LastCommandResult.tryFromMap(map['lastCommand']);

    return ReportedState(
      configSyncedAt: configSyncedAt,
      rtcTimeIso: rtcTimeIso,
      motorBusy: motorBusy,
      lastCommand: lastCommand,
    );
  }

  final int? configSyncedAt;
  final String? rtcTimeIso;
  final bool motorBusy;
  final LastCommandResult? lastCommand;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is ReportedState &&
        other.configSyncedAt == configSyncedAt &&
        other.rtcTimeIso == rtcTimeIso &&
        other.motorBusy == motorBusy &&
        other.lastCommand == lastCommand;
  }

  @override
  int get hashCode =>
      Object.hash(configSyncedAt, rtcTimeIso, motorBusy, lastCommand);
}

/// Evaluates the canonical Phase 4 sync handshake:
/// synced only when `desiredUpdatedAt > 0` and
/// `reportedConfigSyncedAt == desiredUpdatedAt`.
bool isConfigSynced({
  required int? desiredUpdatedAt,
  required int? reportedConfigSyncedAt,
}) {
  if (desiredUpdatedAt == null || desiredUpdatedAt <= 0) {
    return false;
  }
  if (reportedConfigSyncedAt == null) {
    return false;
  }
  return reportedConfigSyncedAt == desiredUpdatedAt;
}
