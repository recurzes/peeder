import 'feeder_config.dart';
import 'schedule_slot.dart';

/// Returns a new list of [schedules] sorted chronologically by `(hour, minute)`.
List<ScheduleSlot> sortSchedules(Iterable<ScheduleSlot> schedules) {
  final sorted = schedules.toList()..sort((a, b) => a.compareByTime(b));
  return sorted;
}

/// Returns `true` when [schedules] already contains a slot at `(hour, minute)`,
/// optionally excluding the slot matching [excludeSlotId] (used when editing an
/// existing slot).
bool hasDuplicateTime(
  Iterable<ScheduleSlot> schedules, {
  required int hour,
  required int minute,
  String? excludeSlotId,
}) {
  for (final slot in schedules) {
    if (excludeSlotId != null && slot.id == excludeSlotId) {
      continue;
    }
    if (slot.hour == hour && slot.minute == minute) {
      return true;
    }
  }
  return false;
}

/// Returns `true` if any two slots in [schedules] share the same `(hour, minute)`.
bool hasAnyDuplicateTimes(Iterable<ScheduleSlot> schedules) {
  final seenTimes = <int>{};
  for (final slot in schedules) {
    if (!seenTimes.add(slot.minutesSinceMidnight)) {
      return true;
    }
  }
  return false;
}

/// Returns `true` if another feeding slot can be added without exceeding
/// [maxScheduleSlots] (`6`).
bool canAddSlot(Iterable<ScheduleSlot> schedules) =>
    schedules.length < maxScheduleSlots;

/// Returns `true` if a feeding slot can be removed while keeping at least
/// [minScheduleSlots] (`1`).
bool canDeleteSlot(Iterable<ScheduleSlot> schedules) =>
    schedules.length > minScheduleSlots;

/// Validates a schedule list against Peeder V1 canonical rules (`1–6` slots,
/// valid clock bounds, no duplicate times).
///
/// Returns `null` when valid, or a human-readable validation message otherwise.
String? validateSchedules(Iterable<ScheduleSlot> schedules) {
  final list = schedules.toList(growable: false);
  if (list.length < minScheduleSlots) {
    return 'At least $minScheduleSlots feeding time is required.';
  }
  if (list.length > maxScheduleSlots) {
    return 'You can set at most $maxScheduleSlots feeding times.';
  }
  for (final slot in list) {
    if (!slot.hasValidTime) {
      return 'Feeding times must be valid 24-hour times.';
    }
  }
  if (hasAnyDuplicateTimes(list)) {
    return 'Feeding times cannot have duplicate times.';
  }
  return null;
}

/// Validates a complete [FeederConfig] before writing to Firebase RTDB.
///
/// Returns `null` when valid, or a human-readable validation message otherwise.
String? validateConfig(FeederConfig config) {
  final scheduleError = validateSchedules(config.schedules);
  if (scheduleError != null) {
    return scheduleError;
  }
  if (!isValidPortionSteps(config.portionSteps)) {
    return 'Portion size must be between $minRotations and $maxRotations rotations.';
  }
  return null;
}

/// Generates the next unique stable slot ID (e.g., `slot-3`) not present in
/// [existing].
String generateNextSlotId(Iterable<ScheduleSlot> existing) {
  final usedIds = existing.map((slot) => slot.id).toSet();
  var candidate = 1;
  while (usedIds.contains('slot-$candidate')) {
    candidate++;
  }
  return 'slot-$candidate';
}
