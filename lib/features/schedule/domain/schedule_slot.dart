import 'package:flutter/foundation.dart';

/// A single daily local-time feeding schedule slot stored under
/// `/devices/{deviceId}/desired_config/schedules`.
@immutable
class ScheduleSlot {
  const ScheduleSlot({
    required this.id,
    required this.hour,
    required this.minute,
    this.enabled = true,
  });

  /// Defensively parses a raw RTDB map into a [ScheduleSlot].
  factory ScheduleSlot.fromMap(
    Map<Object?, Object?> map, {
    String fallbackId = 'slot-1',
  }) {
    final rawId = map['id'];
    final id = rawId is String && rawId.trim().isNotEmpty
        ? rawId.trim()
        : fallbackId;
    final hour = (_parseInt(map['hour']) ?? 8).clamp(0, 23);
    final minute = (_parseInt(map['minute']) ?? 0).clamp(0, 59);
    final enabled = map['enabled'] is bool ? map['enabled'] as bool : true;

    return ScheduleSlot(
      id: id,
      hour: hour,
      minute: minute,
      enabled: enabled,
    );
  }

  final String id;
  final int hour;
  final int minute;
  final bool enabled;

  /// Total minutes elapsed since midnight (`0..1439`).
  int get minutesSinceMidnight => hour * 60 + minute;

  /// Whether [hour] and [minute] are within valid 24-hour clock bounds.
  bool get hasValidTime => hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59;

  /// Returns `true` when [other] has the exact same `(hour, minute)` pair.
  bool hasSameTimeAs(ScheduleSlot other) =>
      hour == other.hour && minute == other.minute;

  /// Chronological comparator ordered by `(hour, minute)`, breaking ties by [id].
  int compareByTime(ScheduleSlot other) {
    final byMinutes = minutesSinceMidnight.compareTo(other.minutesSinceMidnight);
    if (byMinutes != 0) {
      return byMinutes;
    }
    return id.compareTo(other.id);
  }

  /// Formats this slot's time in 12-hour clock format (e.g., `08:00 AM`,
  /// `06:00 PM`) matching Figma `Schedule Row` (`3:105`).
  String format12Hour() => formatScheduleTime12Hour(hour: hour, minute: minute);

  /// Serializes this slot to the canonical camelCase RTDB payload.
  Map<String, Object?> toMap() => <String, Object?>{
    'id': id,
    'hour': hour,
    'minute': minute,
    'enabled': enabled,
  };

  ScheduleSlot copyWith({
    String? id,
    int? hour,
    int? minute,
    bool? enabled,
  }) {
    return ScheduleSlot(
      id: id ?? this.id,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      enabled: enabled ?? this.enabled,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is ScheduleSlot &&
        other.id == id &&
        other.hour == hour &&
        other.minute == minute &&
        other.enabled == enabled;
  }

  @override
  int get hashCode => Object.hash(id, hour, minute, enabled);

  @override
  String toString() =>
      'ScheduleSlot(id: $id, time: ${format12Hour()}, enabled: $enabled)';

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

/// Formats an `(hour, minute)` pair in 12-hour clock format (e.g., `08:00 AM`).
String formatScheduleTime12Hour({
  required int hour,
  required int minute,
}) {
  final safeHour = hour.clamp(0, 23);
  final safeMinute = minute.clamp(0, 59);
  final period = safeHour >= 12 ? 'PM' : 'AM';
  final hour12 = switch (safeHour % 12) {
    0 => 12,
    final h => h,
  };
  final hh = hour12.toString().padLeft(2, '0');
  final mm = safeMinute.toString().padLeft(2, '0');
  return '$hh:$mm $period';
}
