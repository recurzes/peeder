import 'package:flutter/foundation.dart';

import '../../../core/constants/rtdb_paths.dart';

/// Bowl hydration / valve status published at `/devices/{deviceId}/telemetry/waterState`.
enum WaterState {
  ok('OK'),
  low('LOW'),
  refilling('REFILLING'),
  fault('FAULT'),
  unknown('UNKNOWN');

  const WaterState(this.wireValue);

  final String wireValue;

  /// Parses an RTDB `waterState` value defensively, mapping any unrecognized
  /// or missing value to [WaterState.unknown].
  static WaterState fromWire(Object? raw) {
    if (raw is! String) {
      return WaterState.unknown;
    }
    return switch (raw.trim().toUpperCase()) {
      'OK' => WaterState.ok,
      'LOW' => WaterState.low,
      'REFILLING' => WaterState.refilling,
      'FAULT' => WaterState.fault,
      _ => WaterState.unknown,
    };
  }
}

/// Immutable snapshot of `/devices/{deviceId}/telemetry` per `docs/rtdb-contract.md`.
@immutable
class Telemetry {
  const Telemetry({
    this.isOnline = false,
    this.lastSeenAt = 0,
    this.foodLevelPct = 0,
    this.foodDistanceCm,
    this.waterState = WaterState.unknown,
    this.waterRawAdc,
    this.tiltAlertActive = false,
    this.buzzerActive = false,
  });

  /// Defensively parses a raw Firebase RTDB snapshot map into [Telemetry].
  factory Telemetry.fromMap(Map<Object?, Object?> map) {
    return Telemetry(
      isOnline: _parseBool(map['isOnline']),
      lastSeenAt: _parseInt(map['lastSeenAt']) ?? 0,
      foodLevelPct: (_parseInt(map['foodLevelPct']) ?? 0).clamp(0, 100),
      foodDistanceCm: _parseDouble(map['foodDistanceCm']),
      waterState: WaterState.fromWire(map['waterState']),
      waterRawAdc: _parseInt(map['waterRawAdc']),
      tiltAlertActive: _parseBool(map['tiltAlertActive']),
      buzzerActive: _parseBool(map['buzzerActive']),
    );
  }

  final bool isOnline;
  final int lastSeenAt;
  final int foodLevelPct;
  final double? foodDistanceCm;
  final WaterState waterState;
  final int? waterRawAdc;
  final bool tiltAlertActive;
  final bool buzzerActive;

  bool get isLowFood => foodLevelPct < PeederLimits.lowFoodThresholdPct;

  Telemetry copyWith({
    bool? isOnline,
    int? lastSeenAt,
    int? foodLevelPct,
    double? foodDistanceCm,
    WaterState? waterState,
    int? waterRawAdc,
    bool? tiltAlertActive,
    bool? buzzerActive,
  }) {
    return Telemetry(
      isOnline: isOnline ?? this.isOnline,
      lastSeenAt: lastSeenAt ?? this.lastSeenAt,
      foodLevelPct: (foodLevelPct ?? this.foodLevelPct).clamp(0, 100),
      foodDistanceCm: foodDistanceCm ?? this.foodDistanceCm,
      waterState: waterState ?? this.waterState,
      waterRawAdc: waterRawAdc ?? this.waterRawAdc,
      tiltAlertActive: tiltAlertActive ?? this.tiltAlertActive,
      buzzerActive: buzzerActive ?? this.buzzerActive,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is Telemetry &&
        other.isOnline == isOnline &&
        other.lastSeenAt == lastSeenAt &&
        other.foodLevelPct == foodLevelPct &&
        other.foodDistanceCm == foodDistanceCm &&
        other.waterState == waterState &&
        other.waterRawAdc == waterRawAdc &&
        other.tiltAlertActive == tiltAlertActive &&
        other.buzzerActive == buzzerActive;
  }

  @override
  int get hashCode => Object.hash(
    isOnline,
    lastSeenAt,
    foodLevelPct,
    foodDistanceCm,
    waterState,
    waterRawAdc,
    tiltAlertActive,
    buzzerActive,
  );

  static bool _parseBool(Object? raw) {
    if (raw is bool) {
      return raw;
    }
    return false;
  }

  static int? _parseInt(Object? raw) {
    if (raw is int) {
      return raw;
    }
    if (raw is num) {
      return raw.round();
    }
    if (raw is String) {
      return int.tryParse(raw.trim());
    }
    return null;
  }

  static double? _parseDouble(Object? raw) {
    if (raw is num) {
      return raw.toDouble();
    }
    if (raw is String) {
      return double.tryParse(raw.trim());
    }
    return null;
  }
}

/// Evaluates whether the feeder is currently online using both RTDB `isOnline`
/// and server-clock-adjusted staleness (`> 45s` = offline).
bool isTelemetryOnline({
  required Telemetry? telemetry,
  required int nowMs,
  int serverTimeOffsetMs = 0,
  int offlineThresholdMs = PeederLimits.offlineThresholdMs,
}) {
  if (telemetry == null || !telemetry.isOnline || telemetry.lastSeenAt <= 0) {
    return false;
  }
  final estimatedServerNowMs = nowMs + serverTimeOffsetMs;
  final elapsedMs = estimatedServerNowMs - telemetry.lastSeenAt;
  return elapsedMs <= offlineThresholdMs;
}

/// Formats the Figma offline status chip label (e.g. `"Offline · 4 min"`).
String formatOfflineChipLabel({
  required int? lastSeenAtMs,
  required int nowMs,
  int serverTimeOffsetMs = 0,
}) {
  if (lastSeenAtMs == null || lastSeenAtMs <= 0) {
    return 'Offline';
  }
  final estimatedServerNowMs = nowMs + serverTimeOffsetMs;
  final elapsedMs = estimatedServerNowMs - lastSeenAtMs;
  if (elapsedMs < 60000) {
    return 'Offline · <1 min';
  }
  final minutes = elapsedMs ~/ 60000;
  if (minutes < 60) {
    return 'Offline · $minutes min';
  }
  final hours = minutes ~/ 60;
  if (hours < 24) {
    return 'Offline · $hours hr';
  }
  final days = hours ~/ 24;
  return 'Offline · $days d';
}
