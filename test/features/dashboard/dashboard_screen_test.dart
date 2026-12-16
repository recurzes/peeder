import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:peeder/core/theme/app_theme.dart';
import 'package:peeder/features/auth/providers/auth_providers.dart';
import 'package:peeder/features/dashboard/data/telemetry_repository.dart';
import 'package:peeder/features/dashboard/domain/telemetry.dart';
import 'package:peeder/features/dashboard/presentation/dashboard_screen.dart';
import 'package:peeder/features/dashboard/presentation/widgets/water_status_card.dart';
import 'package:peeder/features/dashboard/providers/telemetry_providers.dart';
import 'package:peeder/features/schedule/domain/feeder_config.dart';
import 'package:peeder/features/schedule/domain/reported_state.dart';
import 'package:peeder/features/schedule/providers/config_providers.dart';

class _FakeTelemetryRepository implements TelemetryRepository {
  _FakeTelemetryRepository({
    this.initialTelemetry,
    this.emitInitial = true,
    this.initialOffsetMs = 0,
    this.failWithError,
  });

  final StreamController<Telemetry?> telemetryController =
      StreamController<Telemetry?>.broadcast();
  final StreamController<int> offsetController =
      StreamController<int>.broadcast();

  Telemetry? initialTelemetry;
  bool emitInitial;
  int initialOffsetMs;
  Object? failWithError;
  int watchTelemetryCalls = 0;

  @override
  Stream<Telemetry?> watchTelemetry(String deviceId) async* {
    watchTelemetryCalls++;
    if (failWithError != null) {
      throw failWithError!;
    }
    if (emitInitial) {
      yield initialTelemetry;
    }
    yield* telemetryController.stream;
  }

  @override
  Stream<int> watchServerTimeOffset() async* {
    yield initialOffsetMs;
    yield* offsetController.stream;
  }

  void dispose() {
    unawaited(telemetryController.close());
    unawaited(offsetController.close());
  }
}

Widget _wrapDashboard({
  required TelemetryRepository repository,
  required int fixedNowMs,
  String? deviceId = 'feeder-001',
  FeederConfig? desiredConfig,
  ReportedState? reportedState,
}) {
  return ProviderScope(
    overrides: [
      boundDeviceIdProvider.overrideWith((ref) => Stream<String?>.value(deviceId)),
      telemetryRepositoryProvider.overrideWithValue(repository),
      dashboardClockProvider.overrideWith((ref) => Stream<int>.value(fixedNowMs)),
      desiredConfigProvider.overrideWith(
        (ref) => Stream<FeederConfig>.value(
          desiredConfig ?? FeederConfig.defaults(),
        ),
      ),
      reportedStateProvider.overrideWith(
        (ref) => Stream<ReportedState?>.value(reportedState),
      ),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: const Scaffold(body: DashboardScreen()),
    ),
  );
}

void main() {
  const nowMs = 1734150000000;

  group('Phase 3 Dashboard states & live telemetry', () {
    testWidgets('shows loading, then empty state when device has no telemetry', (
      WidgetTester tester,
    ) async {
      final repo = _FakeTelemetryRepository(emitInitial: false);
      addTearDown(repo.dispose);

      await tester.pumpWidget(_wrapDashboard(repository: repo, fixedNowMs: nowMs));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      repo.telemetryController.add(null);
      await tester.pumpAndSettle();

      expect(find.text('Waiting for your feeder'), findsOneWidget);
      expect(find.textContaining('feeder-001'), findsOneWidget);
    });

    testWidgets('shows error view and retries cleanly when Retry is tapped', (
      WidgetTester tester,
    ) async {
      final repo = _FakeTelemetryRepository(
        failWithError: StateError('stream error'),
      );
      addTearDown(repo.dispose);

      await tester.pumpWidget(_wrapDashboard(repository: repo, fixedNowMs: nowMs));
      await tester.pumpAndSettle();

      expect(find.text('Unable to load feeder status'), findsOneWidget);
      expect(repo.watchTelemetryCalls, 1);

      repo.failWithError = null;
      repo.initialTelemetry = const Telemetry(
        isOnline: true,
        lastSeenAt: nowMs - 5000,
        foodLevelPct: 82,
        waterState: WaterState.ok,
      );

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(repo.watchTelemetryCalls, 2);
      expect(find.text('82%'), findsOneWidget);
    });

    testWidgets(
      'updates live food gauge, low-food warning, water states, and offline banner',
      (WidgetTester tester) async {
        final repo = _FakeTelemetryRepository(
          initialTelemetry: const Telemetry(
            isOnline: true,
            lastSeenAt: nowMs - 10000,
            foodLevelPct: 82,
            waterState: WaterState.ok,
          ),
        );
        addTearDown(repo.dispose);

        await tester.pumpWidget(
          _wrapDashboard(repository: repo, fixedNowMs: nowMs),
        );
        await tester.pumpAndSettle();

        // Healthy online state
        expect(find.text('Feeder online'), findsOneWidget);
        expect(find.text('Offline: running on local RTC'), findsNothing);
        expect(find.text('Food in hopper'), findsOneWidget);
        expect(find.text('82%'), findsOneWidget);
        expect(find.text('Good'), findsOneWidget);
        expect(find.text('Plenty for today'), findsOneWidget);
        expect(find.text('Water bowl'), findsOneWidget);
        expect(find.text('OK'), findsOneWidget);
        expect(find.text('Auto refill is on'), findsOneWidget);

        // Low food (< 15%) + Water FAULT + Offline (> 45s stale, 4 min ago)
        repo.telemetryController.add(
          const Telemetry(
            isOnline: true,
            lastSeenAt: nowMs - 4 * 60000,
            foodLevelPct: 12,
            waterState: WaterState.fault,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Offline · 4 min'), findsOneWidget);
        expect(find.text('Offline: running on local RTC'), findsOneWidget);
        expect(find.text('12%'), findsOneWidget);
        expect(find.text('Low'), findsOneWidget);
        expect(find.text('Refill the hopper soon'), findsOneWidget);
        expect(find.text('Fault'), findsOneWidget);
        expect(find.text('Refill timed out (30 s)'), findsOneWidget);

        // Back online with REFILLING state
        repo.telemetryController.add(
          const Telemetry(
            isOnline: true,
            lastSeenAt: nowMs - 5000,
            foodLevelPct: 50,
            waterState: WaterState.refilling,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Feeder online'), findsOneWidget);
        expect(find.text('Offline: running on local RTC'), findsNothing);
        expect(find.text('Refilling'), findsOneWidget);
        expect(find.text('Refilling bowl...'), findsOneWidget);
      },
    );

    testWidgets(
      'uses serverTimeOffsetProvider to avoid false offline banner when phone clock is skewed',
      (WidgetTester tester) async {
        // Phone clock is 2 minutes ahead of Firebase server -> offset = -120_000ms.
        final repo = _FakeTelemetryRepository(
          initialOffsetMs: -120000,
          initialTelemetry: const Telemetry(
            isOnline: true,
            lastSeenAt: nowMs - 130000,
            foodLevelPct: 75,
            waterState: WaterState.ok,
          ),
        );
        addTearDown(repo.dispose);

        await tester.pumpWidget(
          _wrapDashboard(repository: repo, fixedNowMs: nowMs),
        );
        await tester.pumpAndSettle();

        expect(find.text('Feeder online'), findsOneWidget);
        expect(find.text('Offline: running on local RTC'), findsNothing);
      },
    );

    testWidgets('WaterStatusCard renders LOW, Queued (motorBusy), and UNKNOWN', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(
            body: Column(
              children: [
                WaterStatusCard(waterState: WaterState.low),
                WaterStatusCard(waterState: WaterState.low, motorBusy: true),
                WaterStatusCard(waterState: WaterState.unknown),
              ],
            ),
          ),
        ),
      );

      expect(find.text('Low'), findsOneWidget);
      expect(find.text('Bowl level is low'), findsOneWidget);
      expect(find.text('Queued'), findsOneWidget);
      expect(find.text('Queued until feeding ends'), findsOneWidget);
      expect(find.text('Unknown'), findsOneWidget);
      expect(find.text('Status unavailable'), findsOneWidget);
    });

    testWidgets('shows SyncStatusBadge in Home status strip (Waiting vs Synced)', (
      WidgetTester tester,
    ) async {
      final repo = _FakeTelemetryRepository(
        initialTelemetry: const Telemetry(
          isOnline: true,
          lastSeenAt: nowMs - 5000,
          foodLevelPct: 80,
          waterState: WaterState.ok,
        ),
      );
      final reportedController = StreamController<ReportedState?>.broadcast();
      addTearDown(() {
        repo.dispose();
        unawaited(reportedController.close());
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            boundDeviceIdProvider.overrideWith(
              (ref) => Stream<String?>.value('feeder-001'),
            ),
            telemetryRepositoryProvider.overrideWithValue(repo),
            dashboardClockProvider.overrideWith(
              (ref) => Stream<int>.value(nowMs),
            ),
            desiredConfigProvider.overrideWith(
              (ref) => Stream<FeederConfig>.value(
                const FeederConfig(updatedAt: 1734150000000),
              ),
            ),
            reportedStateProvider.overrideWith((ref) async* {
              yield const ReportedState(configSyncedAt: 1734140000000);
              yield* reportedController.stream;
            }),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            home: const Scaffold(body: DashboardScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Waiting for feeder'), findsOneWidget);

      // Live update from feeder flips badge automatically to Synced to Feeder.
      reportedController.add(
        const ReportedState(configSyncedAt: 1734150000000),
      );
      await tester.pumpAndSettle();
      expect(find.text('Synced to Feeder'), findsOneWidget);
    });
  });
}
