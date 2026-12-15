import 'package:flutter/foundation.dart';

/// Machine-readable activity log categories stored at
/// `/devices/{deviceId}/logs/{logId}/type` per `docs/rtdb-contract.md`.
enum ActivityLogType {
  feedScheduled('FEED_SCHEDULED', 'Feed Scheduled'),
  feedManual('FEED_MANUAL', 'Feed now'),
  waterRefilled('WATER_REFILLED', 'Water Refilled'),
  alertTilt('ALERT_TILT', 'Tilt Alert'),
  alertLowFood('ALERT_LOW_FOOD', 'Low food'),
  alertValveTimeout('ALERT_VALVE_TIMEOUT', 'Refill timeout'),
  unknown('UNKNOWN', 'Feeder Event');

  const ActivityLogType(this.wireValue, this.displayTitle);

  final String wireValue;
  final String displayTitle;

  bool get isFeeding =>
      this == ActivityLogType.feedManual ||
      this == ActivityLogType.feedScheduled;

  bool get isWater => this == ActivityLogType.waterRefilled;

  bool get isAlert =>
      this == ActivityLogType.alertTilt ||
      this == ActivityLogType.alertLowFood ||
      this == ActivityLogType.alertValveTimeout;

  /// Parses an RTDB log `type` value defensively, mapping unknown values to
  /// [ActivityLogType.unknown] for forward compatibility.
  static ActivityLogType fromWire(Object? raw) {
    if (raw is! String) {
      return ActivityLogType.unknown;
    }
    return switch (raw.trim().toUpperCase()) {
      'FEED_SCHEDULED' => ActivityLogType.feedScheduled,
      'FEED_MANUAL' => ActivityLogType.feedManual,
      'WATER_REFILLED' => ActivityLogType.waterRefilled,
      'ALERT_TILT' => ActivityLogType.alertTilt,
      'ALERT_LOW_FOOD' => ActivityLogType.alertLowFood,
      'ALERT_VALVE_TIMEOUT' => ActivityLogType.alertValveTimeout,
      _ => ActivityLogType.unknown,
    };
  }
}

/// Top category filter chips on Figma `08 History` (`6:380`).
enum HistoryFilterCategory {
  all('All'),
  feeding('Feeding'),
  water('Water'),
  alerts('Alerts');

  const HistoryFilterCategory(this.label);

  final String label;

  bool matches(ActivityLogType type) {
    return switch (this) {
      HistoryFilterCategory.all => true,
      HistoryFilterCategory.feeding => type.isFeeding,
      HistoryFilterCategory.water => type.isWater,
      HistoryFilterCategory.alerts => type.isAlert,
    };
  }
}

/// Immutable event log entry stored at `/devices/{deviceId}/logs/{logId}`.
@immutable
class ActivityLog {
  const ActivityLog({
    required this.id,
    required this.type,
    required this.message,
    required this.timestamp,
  });

  /// Defensively parses a raw Firebase RTDB log entry map.
  factory ActivityLog.fromMap(String id, Map<Object?, Object?> map) {
    final type = ActivityLogType.fromWire(map['type']);
    final rawMessage = map['message'];
    final message = rawMessage is String && rawMessage.trim().isNotEmpty
        ? rawMessage.trim()
        : type.displayTitle;
    final timestamp = _parseInt(map['timestamp']) ?? 0;

    return ActivityLog(
      id: id,
      type: type,
      message: message,
      timestamp: timestamp < 0 ? 0 : timestamp,
    );
  }

  final String id;
  final ActivityLogType type;
  final String message;
  final int timestamp;

  DateTime get localDateTime =>
      DateTime.fromMillisecondsSinceEpoch(timestamp).toLocal();

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is ActivityLog &&
        other.id == id &&
        other.type == type &&
        other.message == message &&
        other.timestamp == timestamp;
  }

  @override
  int get hashCode => Object.hash(id, type, message, timestamp);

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

/// Chronological day group of [ActivityLog] items for the History screen.
@immutable
class ActivityLogDayGroup {
  const ActivityLogDayGroup({
    required this.label,
    required this.day,
    required this.logs,
  });

  final String label;
  final DateTime day;
  final List<ActivityLog> logs;
}

/// Sorts [logs] descending by [ActivityLog.timestamp] (newest first), breaking
/// ties deterministically by descending [ActivityLog.id].
List<ActivityLog> sortLogsNewestFirst(Iterable<ActivityLog> logs) {
  final sorted = logs.toList()
    ..sort((a, b) {
      final byTime = b.timestamp.compareTo(a.timestamp);
      if (byTime != 0) {
        return byTime;
      }
      return b.id.compareTo(a.id);
    });
  return sorted;
}

/// Filters [logs] by [category] while preserving newest-first ordering.
List<ActivityLog> filterLogsByCategory(
  Iterable<ActivityLog> logs,
  HistoryFilterCategory category,
) {
  if (category == HistoryFilterCategory.all) {
    return sortLogsNewestFirst(logs);
  }
  return sortLogsNewestFirst(
    logs.where((log) => category.matches(log.type)),
  );
}

const List<String> _monthNames = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Formats a local calendar day section heading (`Today`, `Yesterday`, or
/// `Dec 14` / `Dec 14, 2025`) matching Figma `08 History` (`6:380`).
String formatLogDayLabel(DateTime localTime, {DateTime? now}) {
  final reference = (now ?? DateTime.now()).toLocal();
  final today = DateTime(reference.year, reference.month, reference.day);
  final target = DateTime(localTime.year, localTime.month, localTime.day);
  final diffDays = today.difference(target).inDays;

  if (diffDays == 0) {
    return 'Today';
  }
  if (diffDays == 1) {
    return 'Yesterday';
  }
  final month = _monthNames[localTime.month - 1];
  if (localTime.year == reference.year) {
    return '$month ${localTime.day}';
  }
  return '$month ${localTime.day}, ${localTime.year}';
}

/// Formats a local event timestamp as `h:mm a` (e.g., `2:14 PM`, `8:00 AM`)
/// matching Figma `Log Item` (`3:160`).
String formatLogTime12Hour(DateTime localTime) {
  final period = localTime.hour >= 12 ? 'PM' : 'AM';
  final hour12 = switch (localTime.hour % 12) {
    0 => 12,
    final h => h,
  };
  final minute = localTime.minute.toString().padLeft(2, '0');
  return '$hour12:$minute $period';
}

/// Groups newest-first [logs] by local calendar day.
List<ActivityLogDayGroup> groupLogsByDay(
  Iterable<ActivityLog> logs, {
  DateTime? now,
}) {
  final sorted = sortLogsNewestFirst(logs);
  final groups = <ActivityLogDayGroup>[];

  for (final log in sorted) {
    final local = log.localDateTime;
    final day = DateTime(local.year, local.month, local.day);
    if (groups.isNotEmpty && groups.last.day == day) {
      groups.last.logs.add(log);
    } else {
      groups.add(
        ActivityLogDayGroup(
          label: formatLogDayLabel(local, now: now),
          day: day,
          logs: <ActivityLog>[log],
        ),
      );
    }
  }
  return groups;
}
