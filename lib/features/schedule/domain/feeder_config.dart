import 'package:flutter/foundation.dart';

import '../../../core/constants/rtdb_paths.dart';
import 'schedule_slot.dart';
import 'schedule_validation.dart';

/// Canonical stepper conversion constant for the 28BYJ-48 auger motor.
const int stepsPerRotation = PeederLimits.stepsPerRotation;

/// Minimum allowed meal portion in full auger rotations.
const int minRotations = PeederLimits.minPortionRotations;

/// Maximum allowed meal portion in full auger rotations.
const int maxRotations = PeederLimits.maxPortionRotations;

/// Minimum allowed `portionSteps` value (`2048`).
const int minPortionSteps = minRotations * stepsPerRotation;

/// Maximum allowed `portionSteps` value (`10240`).
const int maxPortionSteps = maxRotations * stepsPerRotation;

/// Minimum allowed daily feeding schedule slots (`1`).
const int minScheduleSlots = PeederLimits.minScheduleSlots;

/// Maximum allowed daily feeding schedule slots (`6`).
const int maxScheduleSlots = PeederLimits.maxScheduleSlots;

/// Converts raw stepper [steps] to UI rotations, safely clamped to `1..5`.
int rotationsFromSteps(int steps) =>
    (steps / stepsPerRotation).round().clamp(minRotations, maxRotations);

/// Converts UI [rotations] (clamped to `1..5`) to RTDB `portionSteps`
/// (`rotations * 2048`).
int stepsFromRotations(int rotations) =>
    rotations.clamp(minRotations, maxRotations) * stepsPerRotation;

/// Returns `true` when [rotations] lies within `[1, 5]`.
bool isValidRotations(int rotations) =>
    rotations >= minRotations && rotations <= maxRotations;

/// Returns `true` when [steps] lies within `[2048, 10240]`.
bool isValidPortionSteps(int steps) =>
    steps >= minPortionSteps && steps <= maxPortionSteps;

/// Owner-authored feeder configuration stored at
/// `/devices/{deviceId}/desired_config` per `docs/rtdb-contract.md`.
@immutable
class FeederConfig {
  const FeederConfig({
    this.schedules = defaultSchedules,
    this.portionSteps = stepsPerRotation,
    this.autoWaterEnabled = true,
    this.updatedAt = 0,
  });

  /// Safe fallback configuration when `/devices/{deviceId}/desired_config` has
  /// not been seeded yet.
  factory FeederConfig.defaults() => const FeederConfig();

  /// Defensively parses a raw Firebase RTDB snapshot map into [FeederConfig].
  ///
  /// Handles Firebase RTDB array quirks where `schedules` may arrive as either
  /// a `List<Object?>` (potentially containing `null` holes) or a
  /// `Map<Object?, Object?>` keyed by stringified integers (`"0"`, `"1"`, ...).
  factory FeederConfig.fromMap(Map<Object?, Object?> map) {
    final parsedSchedules = _parseSchedules(map['schedules']);
    final rawPortionSteps = _parseInt(map['portionSteps']);
    final portionSteps = rawPortionSteps == null
        ? stepsPerRotation
        : rawPortionSteps.clamp(minPortionSteps, maxPortionSteps);
    final autoWaterEnabled = map['autoWaterEnabled'] is bool
        ? map['autoWaterEnabled'] as bool
        : true;
    final updatedAt = _parseInt(map['updatedAt']) ?? 0;

    return FeederConfig(
      schedules: parsedSchedules,
      portionSteps: portionSteps,
      autoWaterEnabled: autoWaterEnabled,
      updatedAt: updatedAt < 0 ? 0 : updatedAt,
    );
  }

  static const List<ScheduleSlot> defaultSchedules = <ScheduleSlot>[
    ScheduleSlot(id: 'slot-1', hour: 8, minute: 0, enabled: true),
    ScheduleSlot(id: 'slot-2', hour: 18, minute: 0, enabled: true),
  ];

  final List<ScheduleSlot> schedules;
  final int portionSteps;
  final bool autoWaterEnabled;
  final int updatedAt;

  /// Portion size expressed in user-facing auger rotations (`1..5`).
  int get rotations => rotationsFromSteps(portionSteps);

  /// Returns a chronologically sorted copy of [schedules].
  List<ScheduleSlot> get sortedSchedules => sortSchedules(schedules);

  /// Serializes this config to the canonical camelCase RTDB map.
  Map<String, Object?> toMap({bool includeUpdatedAt = true}) =>
      <String, Object?>{
        'schedules': schedules.map((slot) => slot.toMap()).toList(),
        'portionSteps': portionSteps,
        'autoWaterEnabled': autoWaterEnabled,
        if (includeUpdatedAt) 'updatedAt': updatedAt,
      };

  /// Returns `true` if the editable user settings (`schedules`, `portionSteps`,
  /// `autoWaterEnabled`) match [other], ignoring [updatedAt] and list order.
  bool hasSameSettingsAs(FeederConfig other) {
    return portionSteps == other.portionSteps &&
        autoWaterEnabled == other.autoWaterEnabled &&
        listEquals(sortedSchedules, other.sortedSchedules);
  }

  FeederConfig copyWith({
    List<ScheduleSlot>? schedules,
    int? portionSteps,
    bool? autoWaterEnabled,
    int? updatedAt,
  }) {
    return FeederConfig(
      schedules: schedules ?? this.schedules,
      portionSteps: portionSteps ?? this.portionSteps,
      autoWaterEnabled: autoWaterEnabled ?? this.autoWaterEnabled,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is FeederConfig &&
        listEquals(other.schedules, schedules) &&
        other.portionSteps == portionSteps &&
        other.autoWaterEnabled == autoWaterEnabled &&
        other.updatedAt == updatedAt;
  }

  @override
  int get hashCode => Object.hash(
    Object.hashAll(schedules),
    portionSteps,
    autoWaterEnabled,
    updatedAt,
  );

  static List<ScheduleSlot> _parseSchedules(Object? raw) {
    final slots = <ScheduleSlot>[];
    final seenIds = <String>{};

    void addSlotFromEntry(Map<Object?, Object?> entry, String fallbackId) {
      var slot = ScheduleSlot.fromMap(entry, fallbackId: fallbackId);
      if (seenIds.contains(slot.id)) {
        slot = slot.copyWith(id: generateNextSlotId(slots));
      }
      seenIds.add(slot.id);
      slots.add(slot);
    }

    if (raw is List<Object?>) {
      for (var i = 0; i < raw.length; i++) {
        final item = raw[i];
        if (item is Map<Object?, Object?>) {
          addSlotFromEntry(item, 'slot-${i + 1}');
        }
      }
      return slots;
    }

    if (raw is Map<Object?, Object?>) {
      final entries = raw.entries.toList()
        ..sort((a, b) {
          final aKey = a.key?.toString() ?? '';
          final bKey = b.key?.toString() ?? '';
          final aInt = int.tryParse(aKey);
          final bInt = int.tryParse(bKey);
          if (aInt != null && bInt != null) {
            return aInt.compareTo(bInt);
          }
          return aKey.compareTo(bKey);
        });

      var index = 0;
      for (final entry in entries) {
        final item = entry.value;
        if (item is Map<Object?, Object?>) {
          index++;
          final rawKey = entry.key?.toString().trim();
          final fallbackId =
              rawKey != null && rawKey.isNotEmpty && int.tryParse(rawKey) == null
              ? rawKey
              : 'slot-$index';
          addSlotFromEntry(item, fallbackId);
        }
      }
      return slots;
    }

    return slots;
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
}
