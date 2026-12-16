import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:peeder/core/theme/app_theme.dart';
import 'package:peeder/features/auth/providers/auth_providers.dart';
import 'package:peeder/features/dashboard/data/command_repository.dart';
import 'package:peeder/features/dashboard/domain/telemetry.dart';
import 'package:peeder/features/dashboard/presentation/dashboard_screen.dart';
import 'package:peeder/features/dashboard/providers/feed_now_controller.dart';
import 'package:peeder/features/dashboard/providers/telemetry_providers.dart';
import 'package:peeder/features/schedule/data/config_repository.dart';
import 'package:peeder/features/schedule/domain/feeder_config.dart';
import 'package:peeder/features/schedule/domain/reported_state.dart';
import 'package:peeder/features/schedule/providers/config_providers.dart';

class _DrillCommandRepo implements CommandRepository {
  int _counter = 0;
  final List<String> manualFeedIds = <String>[];
  final List<String> silenceIds = <String>[];

  @override
  Future<String> sendManualFeed(String deviceId) async {
    _counter++;
    final id = 'drill-feed-$_counter';
    manualFeedIds.add(id);
    return id;
  }

  @override
  Future<String> sendManualWater(String deviceId) async => 'drill-water-1';

  @override
  Future<String> sendSilenceAlarm(String deviceId) async {
    _counter++;
    final id = 'drill-silence-$_counter';
    silenceIds.add(id);
    return id;
  }
}

class _DrillConfigRepo implements ConfigRepository {
  _DrillConfigRepo({required this.initialConfig, this.initialReported});

  final StreamController<FeederConfig> configController =
      StreamController<FeederConfig>.broadcast();
  final StreamController<ReportedState?> reportedController =
      StreamController<ReportedState?>.broadcast();

  FeederConfig initialConfig;
  ReportedState? initialReported;
  final List<FeederConfig> saves = <FeederConfig>[];
  int _ts = 1734150001000;

  int get latestUpdatedAt => _ts - 1000;

  @override
  Stream<FeederConfig> watchDesiredConfig(String deviceId) async* {
    yield initialConfig;
    yield* configController.stream;
  }

  @override
  Future<void> saveDesiredConfig(String deviceId, FeederConfig config) async {
    saves.add(config);
    final updatedAt = _ts;
    _ts += 1000;
    configController.add(config.copyWith(updatedAt: updatedAt));
  }

  @override
  Stream<ReportedState?> watchReportedState(String deviceId) async* {
    yield initialReported;
    yield* reportedController.stream;
  }

  void dispose() {
    unawaited(configController.close());
    unawaited(reportedController.close());
  }
}

void main() {
  const baseNow = 1734150000000;

  group('Phase 8 Automated App-Side Failure Drills', () {
    testWidgets(
      'Drill 1: Wi-Fi drops right after Feed Now -> offline banner + EXPIRED/35s safety unlock',
      (WidgetTester tester) async {
        final commands = _DrillCommandRepo();
        final configRepo = _DrillConfigRepo(
          initialConfig: const FeederConfig(updatedAt: baseNow),
          initialReported: const ReportedState(configSyncedAt: baseNow),
        );
        final telemetryController = StreamController<Telemetry?>.broadcast();
        final clockController = StreamController<int>.broadcast();
        addTearDown(() {
          configRepo.dispose();
          unawaited(telemetryController.close());
          unawaited(clockController.close());
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              boundDeviceIdProvider.overrideWith(
                (ref) => Stream<String?>.value('feeder-001'),
              ),
              commandRepositoryProvider.overrideWithValue(commands),
              configRepositoryProvider.overrideWithValue(configRepo),
              telemetryProvider.overrideWith((ref) async* {
                yield const Telemetry(
                  isOnline: true,
                  lastSeenAt: baseNow,
                  foodLevelPct: 78,
                  waterState: WaterState.ok,
                );
                yield* telemetryController.stream;
              }),
              serverTimeOffsetProvider.overrideWith((ref) => Stream<int>.value(0)),
              dashboardClockProvider.overrideWith((ref) async* {
                yield baseNow + 5000;
                yield* clockController.stream;
              }),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const Scaffold(body: DashboardScreen()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // User taps Feed Now right as Wi-Fi drops.
        await tester.scrollUntilVisible(find.text('Feed now'), 200);
        await tester.tap(find.text('Feed now'));
        await tester.pump();
        expect(find.text('Dispensing…'), findsOneWidget);

        // 46 seconds later with no heartbeat -> offline banner appears; 35s timer unlocks command.
        clockController.add(baseNow + 46000);
        await tester.pump(const Duration(seconds: 35));
        await tester.pumpAndSettle();

        expect(find.text('Feeder offline'), findsOneWidget);
        expect(
          find.text('No response from feeder — command timed out.'),
          findsWidgets,
        );

        await tester.drag(find.byType(ListView), const Offset(0, 600));
        await tester.pumpAndSettle();
        expect(find.text('Offline: running on local RTC'), findsOneWidget);
      },
    );

    testWidgets(
      'Drill 3 & 4: Water FAULT recovery + Tilt interrupt with Silence Alarm restore healthy Dashboard',
      (WidgetTester tester) async {
        final commands = _DrillCommandRepo();
        final configRepo = _DrillConfigRepo(
          initialConfig: const FeederConfig(
            autoWaterEnabled: true,
            updatedAt: baseNow,
          ),
          initialReported: const ReportedState(configSyncedAt: baseNow),
        );
        final telemetryController = StreamController<Telemetry?>.broadcast();
        addTearDown(() {
          configRepo.dispose();
          unawaited(telemetryController.close());
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              boundDeviceIdProvider.overrideWith(
                (ref) => Stream<String?>.value('feeder-001'),
              ),
              commandRepositoryProvider.overrideWithValue(commands),
              configRepositoryProvider.overrideWithValue(configRepo),
              telemetryProvider.overrideWith((ref) async* {
                yield const Telemetry(
                  isOnline: true,
                  lastSeenAt: baseNow - 5000,
                  foodLevelPct: 60,
                  waterState: WaterState.fault,
                  tiltAlertActive: true,
                  buzzerActive: true,
                );
                yield* telemetryController.stream;
              }),
              serverTimeOffsetProvider.overrideWith((ref) => Stream<int>.value(0)),
              dashboardClockProvider.overrideWith((ref) => Stream<int>.value(baseNow)),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const Scaffold(body: DashboardScreen()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Both Tilt Alert + Silence Alarm and Water Fault + Resume Auto Refill are visible.
        expect(find.text('Feeder tipped over'), findsOneWidget);
        expect(find.text('Silence alarm'), findsOneWidget);

        // Silence the tilt alarm first.
        await tester.tap(find.text('Silence alarm'));
        await tester.pump();
        expect(commands.silenceIds.length, 1);

        telemetryController.add(
          const Telemetry(
            isOnline: true,
            lastSeenAt: baseNow - 3000,
            foodLevelPct: 60,
            waterState: WaterState.fault,
            tiltAlertActive: false,
            buzzerActive: false,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Feeder tipped over'), findsNothing);
        expect(find.text('Silence alarm'), findsNothing);

        // Now complete the 2-step Water FAULT recovery handshake.
        await tester.scrollUntilVisible(find.text('Resume auto refill'), 200);
        await tester.tap(find.text('Resume auto refill'));
        await tester.pump();
        expect(configRepo.saves.single.autoWaterEnabled, isFalse);

        // Feeder acknowledges Step 1 -> app executes Step 2 automatically.
        configRepo.reportedController.add(
          ReportedState(configSyncedAt: configRepo.latestUpdatedAt),
        );
        await tester.pumpAndSettle();
        expect(configRepo.saves.length, 2);
        expect(configRepo.saves[1].autoWaterEnabled, isTrue);

        // Feeder clears FAULT -> OK.
        telemetryController.add(
          const Telemetry(
            isOnline: true,
            lastSeenAt: baseNow - 1000,
            foodLevelPct: 60,
            waterState: WaterState.ok,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('OK'), findsOneWidget);
        expect(find.text('Resume auto refill'), findsNothing);
      },
    );
  });
}
