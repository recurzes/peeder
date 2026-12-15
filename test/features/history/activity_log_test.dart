import 'package:flutter_test/flutter_test.dart';
import 'package:peeder/features/history/domain/activity_log.dart';

void main() {
  group('ActivityLogType.fromWire', () {
    test('parses all 6 canonical types and falls back to unknown safely', () {
      expect(
        ActivityLogType.fromWire('FEED_SCHEDULED'),
        ActivityLogType.feedScheduled,
      );
      expect(
        ActivityLogType.fromWire('feed_manual'),
        ActivityLogType.feedManual,
      );
      expect(
        ActivityLogType.fromWire(' WATER_REFILLED '),
        ActivityLogType.waterRefilled,
      );
      expect(
        ActivityLogType.fromWire('ALERT_TILT'),
        ActivityLogType.alertTilt,
      );
      expect(
        ActivityLogType.fromWire('ALERT_LOW_FOOD'),
        ActivityLogType.alertLowFood,
      );
      expect(
        ActivityLogType.fromWire('ALERT_VALVE_TIMEOUT'),
        ActivityLogType.alertValveTimeout,
      );
      expect(ActivityLogType.fromWire('FUTURE_TYPE'), ActivityLogType.unknown);
      expect(ActivityLogType.fromWire(null), ActivityLogType.unknown);
    });
  });

  group('ActivityLog parsing, sorting, filtering & day grouping', () {
    test('parses RTDB map defensively with safe fallbacks', () {
      final log = ActivityLog.fromMap('log-001', const <Object?, Object?>{
        'type': 'FEED_MANUAL',
        'message': 'Manual feed dispensed (1 portion)',
        'timestamp': 1734157200000,
      });

      expect(log.id, 'log-001');
      expect(log.type, ActivityLogType.feedManual);
      expect(log.message, 'Manual feed dispensed (1 portion)');
      expect(log.timestamp, 1734157200000);

      final fallback = ActivityLog.fromMap('log-empty', const <Object?, Object?>{});
      expect(fallback.type, ActivityLogType.unknown);
      expect(fallback.message, 'Feeder Event');
      expect(fallback.timestamp, 0);
    });

    test('sorts newest-first and filters accurately by category', () {
      final logs = <ActivityLog>[
        const ActivityLog(
          id: '1',
          type: ActivityLogType.feedScheduled,
          message: 'Scheduled',
          timestamp: 1000,
        ),
        const ActivityLog(
          id: '2',
          type: ActivityLogType.waterRefilled,
          message: 'Water',
          timestamp: 2000,
        ),
        const ActivityLog(
          id: '3',
          type: ActivityLogType.alertTilt,
          message: 'Tilt',
          timestamp: 3000,
        ),
        const ActivityLog(
          id: '4',
          type: ActivityLogType.feedManual,
          message: 'Manual',
          timestamp: 4000,
        ),
      ];

      final sorted = sortLogsNewestFirst(logs);
      expect(sorted.map((e) => e.id).toList(), <String>['4', '3', '2', '1']);

      expect(
        filterLogsByCategory(logs, HistoryFilterCategory.feeding)
            .map((e) => e.id)
            .toList(),
        <String>['4', '1'],
      );
      expect(
        filterLogsByCategory(logs, HistoryFilterCategory.water)
            .map((e) => e.id)
            .toList(),
        <String>['2'],
      );
      expect(
        filterLogsByCategory(logs, HistoryFilterCategory.alerts)
            .map((e) => e.id)
            .toList(),
        <String>['3'],
      );
    });

    test('formats day labels, 12-hour times, and groups logs by local day', () {
      final now = DateTime(2026, 12, 15, 14, 30);
      final todayMorning = DateTime(2026, 12, 15, 8, 0);
      final todayAfternoon = DateTime(2026, 12, 15, 14, 14);
      final yesterdayEvening = DateTime(2026, 12, 14, 18, 5);
      final earlierThisYear = DateTime(2026, 12, 10, 0, 5);
      final lastYear = DateTime(2025, 11, 20, 12, 0);

      expect(formatLogDayLabel(todayMorning, now: now), 'Today');
      expect(formatLogDayLabel(yesterdayEvening, now: now), 'Yesterday');
      expect(formatLogDayLabel(earlierThisYear, now: now), 'Dec 10');
      expect(formatLogDayLabel(lastYear, now: now), 'Nov 20, 2025');

      expect(formatLogTime12Hour(todayMorning), '8:00 AM');
      expect(formatLogTime12Hour(todayAfternoon), '2:14 PM');
      expect(formatLogTime12Hour(earlierThisYear), '12:05 AM');
      expect(formatLogTime12Hour(lastYear), '12:00 PM');

      final groups = groupLogsByDay(
        <ActivityLog>[
          ActivityLog(
            id: 'a',
            type: ActivityLogType.feedScheduled,
            message: 'Morning',
            timestamp: todayMorning.millisecondsSinceEpoch,
          ),
          ActivityLog(
            id: 'b',
            type: ActivityLogType.feedManual,
            message: 'Afternoon',
            timestamp: todayAfternoon.millisecondsSinceEpoch,
          ),
          ActivityLog(
            id: 'c',
            type: ActivityLogType.waterRefilled,
            message: 'Yesterday water',
            timestamp: yesterdayEvening.millisecondsSinceEpoch,
          ),
        ],
        now: now,
      );

      expect(groups.length, 2);
      expect(groups[0].label, 'Today');
      expect(groups[0].logs.map((e) => e.id).toList(), <String>['b', 'a']);
      expect(groups[1].label, 'Yesterday');
      expect(groups[1].logs.map((e) => e.id).toList(), <String>['c']);
    });
  });
}
