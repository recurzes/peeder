import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:peeder/core/theme/app_theme.dart';
import 'package:peeder/features/auth/providers/auth_providers.dart';
import 'package:peeder/features/history/data/log_repository.dart';
import 'package:peeder/features/history/domain/activity_log.dart';
import 'package:peeder/features/history/presentation/history_screen.dart';
import 'package:peeder/features/history/providers/history_providers.dart';

class _FakeLogRepository implements LogRepository {
  _FakeLogRepository({
    this.initialLogs = const <ActivityLog>[],
    this.emitInitial = true,
    this.failWithError,
  });

  final StreamController<List<ActivityLog>> controller =
      StreamController<List<ActivityLog>>.broadcast();

  List<ActivityLog> initialLogs;
  bool emitInitial;
  Object? failWithError;
  int watchCalls = 0;

  @override
  Stream<List<ActivityLog>> watchLogs(String deviceId, {int limit = 30}) async* {
    watchCalls++;
    if (failWithError != null) {
      throw failWithError!;
    }
    if (emitInitial) {
      yield sortLogsNewestFirst(initialLogs);
    }
    yield* controller.stream.map(sortLogsNewestFirst);
  }

  void dispose() {
    unawaited(controller.close());
  }
}

Widget _wrapHistory({
  required LogRepository repository,
  required DateTime fixedNow,
  String? deviceId = 'feeder-001',
}) {
  return ProviderScope(
    overrides: [
      boundDeviceIdProvider.overrideWith((ref) => Stream<String?>.value(deviceId)),
      logRepositoryProvider.overrideWithValue(repository),
      historyNowProvider.overrideWithValue(() => fixedNow),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: const Scaffold(body: HistoryScreen()),
    ),
  );
}

void main() {
  final fixedNow = DateTime(2026, 12, 15, 16, 0);

  group('Phase 6 HistoryScreen', () {
    testWidgets('shows loading state then empty state when device has no logs', (
      WidgetTester tester,
    ) async {
      final repo = _FakeLogRepository(emitInitial: false);
      addTearDown(repo.dispose);

      await tester.pumpWidget(_wrapHistory(repository: repo, fixedNow: fixedNow));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      repo.controller.add(const <ActivityLog>[]);
      await tester.pumpAndSettle();

      expect(find.text('No activity recorded yet'), findsOneWidget);
    });

    testWidgets('shows error view and retries cleanly when Retry is tapped', (
      WidgetTester tester,
    ) async {
      final repo = _FakeLogRepository(failWithError: StateError('log error'));
      addTearDown(repo.dispose);

      await tester.pumpWidget(_wrapHistory(repository: repo, fixedNow: fixedNow));
      await tester.pumpAndSettle();

      expect(find.text('Unable to load activity history'), findsOneWidget);
      expect(repo.watchCalls, 1);

      repo.failWithError = null;
      repo.initialLogs = <ActivityLog>[
        ActivityLog(
          id: 'log-1',
          type: ActivityLogType.feedManual,
          message: 'Manual feed dispensed (1 portion)',
          timestamp: DateTime(2026, 12, 15, 14, 14).millisecondsSinceEpoch,
        ),
      ];

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(repo.watchCalls, 2);
      expect(find.text('Feed now'), findsOneWidget);
    });

    testWidgets(
      'renders day-grouped newest-first logs, supports category filters, and updates live',
      (WidgetTester tester) async {
        final initial = <ActivityLog>[
          ActivityLog(
            id: 'log-old',
            type: ActivityLogType.waterRefilled,
            message: 'Water bowl refilled to OK',
            timestamp: DateTime(2026, 12, 14, 18, 0).millisecondsSinceEpoch,
          ),
          ActivityLog(
            id: 'log-morning',
            type: ActivityLogType.feedScheduled,
            message: 'Dispensed 1 portion',
            timestamp: DateTime(2026, 12, 15, 8, 0).millisecondsSinceEpoch,
          ),
          ActivityLog(
            id: 'log-tilt',
            type: ActivityLogType.alertTilt,
            message: 'Feeder tilt detected',
            timestamp: DateTime(2026, 12, 15, 11, 30).millisecondsSinceEpoch,
          ),
        ];

        final repo = _FakeLogRepository(initialLogs: initial);
        addTearDown(repo.dispose);

        await tester.pumpWidget(
          _wrapHistory(repository: repo, fixedNow: fixedNow),
        );
        await tester.pumpAndSettle();

        expect(find.text('Today'), findsOneWidget);
        expect(find.text('2 events'), findsOneWidget);
        expect(find.text('Yesterday'), findsOneWidget);
        expect(find.text('1 event'), findsOneWidget);

        // Newest-first ordering within Today: 11:30 AM above 8:00 AM.
        expect(
          tester.getTopLeft(find.text('Tilt Alert')).dy,
          lessThan(tester.getTopLeft(find.text('Feed Scheduled')).dy),
        );

        // Filter to Alerts.
        await tester.tap(find.text('Alerts'));
        await tester.pumpAndSettle();
        expect(find.text('Tilt Alert'), findsOneWidget);
        expect(find.text('Feed Scheduled'), findsNothing);
        expect(find.text('Water Refilled'), findsNothing);

        // Filter back to All and stream a brand-new FEED_MANUAL entry live.
        await tester.tap(find.text('All'));
        await tester.pumpAndSettle();

        final liveFeed = ActivityLog(
          id: 'log-live',
          type: ActivityLogType.feedManual,
          message: 'Manual feed dispensed (2 portions)',
          timestamp: DateTime(2026, 12, 15, 15, 45).millisecondsSinceEpoch,
        );
        repo.controller.add(<ActivityLog>[...initial, liveFeed]);
        await tester.pumpAndSettle();

        expect(find.text('3 events'), findsOneWidget);
        expect(find.text('Feed now'), findsOneWidget);
        expect(find.text('3:45 PM'), findsOneWidget);
        expect(
          tester.getTopLeft(find.text('Feed now')).dy,
          lessThan(tester.getTopLeft(find.text('Tilt Alert')).dy),
        );
      },
    );
  });
}
