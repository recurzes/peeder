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

class _FakeCommandRepository implements CommandRepository {
  int silenceCalls = 0;
  int _counter = 0;
  final List<String> silenceIds = <String>[];

  @override
  Future<String> sendManualFeed(String deviceId) async {
    _counter++;
    return 'feed-$_counter';
  }

  @override
  Future<String> sendManualWater(String deviceId) async => 'water-1';

  @override
  Future<String> sendSilenceAlarm(String deviceId) async {
    silenceCalls++;
    _counter++;
    final id = 'silence-$_counter';
    silenceIds.add(id);
    return id;
  }
}

class _FakeConfigRepository implements ConfigRepository {
  _FakeConfigRepository({
    required this.initialConfig,
    this.initialReportedState,
  });

  final StreamController<FeederConfig> configController =
      StreamController<FeederConfig>.broadcast();
  final StreamController<ReportedState?> reportedController =
      StreamController<ReportedState?>.broadcast();

  FeederConfig initialConfig;
  ReportedState? initialReportedState;
  final List<FeederConfig> savedConfigs = <FeederConfig>[];
  int _nextUpdatedAt = 1734150001000;

  int get lastEchoedUpdatedAt => _nextUpdatedAt - 1000;

  @override
  Stream<FeederConfig> watchDesiredConfig(String deviceId) async* {
    yield initialConfig;
    yield* configController.stream;
  }

  @override
  Future<void> saveDesiredConfig(String deviceId, FeederConfig config) async {
    savedConfigs.add(config);
    final ts = _nextUpdatedAt;
    _nextUpdatedAt += 1000;
    configController.add(config.copyWith(updatedAt: ts));
  }

  @override
  Stream<ReportedState?> watchReportedState(String deviceId) async* {
    yield initialReportedState;
    yield* reportedController.stream;
  }

  void dispose() {
    unawaited(configController.close());
    unawaited(reportedController.close());
  }
}

Widget _wrapDashboard({
  required _FakeCommandRepository commands,
  required _FakeConfigRepository configRepo,
  required Stream<Telemetry?> telemetryStream,
  required int fixedNowMs,
}) {
  return ProviderScope(
    overrides: [
      boundDeviceIdProvider.overrideWith(
        (ref) => Stream<String?>.value('feeder-001'),
      ),
      commandRepositoryProvider.overrideWithValue(commands),
      configRepositoryProvider.overrideWithValue(configRepo),
      telemetryProvider.overrideWith((ref) => telemetryStream),
      serverTimeOffsetProvider.overrideWith((ref) => Stream<int>.value(0)),
      dashboardClockProvider.overrideWith((ref) => Stream<int>.value(fixedNowMs)),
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

  group('Phase 6 Alerts, Silence Alarm & Water Fault Recovery', () {
    testWidgets(
      'displays Tilt Alert banner and Silence alarm button, sends SILENCE_ALARM, and resolves when buzzer clears',
      (WidgetTester tester) async {
        final commands = _FakeCommandRepository();
        final configRepo = _FakeConfigRepository(
          initialConfig: const FeederConfig(updatedAt: nowMs),
          initialReportedState: const ReportedState(configSyncedAt: nowMs),
        );
        final telemetryController = StreamController<Telemetry?>.broadcast();
        addTearDown(() {
          configRepo.dispose();
          unawaited(telemetryController.close());
        });

        await tester.pumpWidget(
          _wrapDashboard(
            commands: commands,
            configRepo: configRepo,
            telemetryStream: () async* {
              yield const Telemetry(
                isOnline: true,
                lastSeenAt: nowMs - 5000,
                foodLevelPct: 12,
                waterState: WaterState.ok,
                tiltAlertActive: true,
                buzzerActive: true,
              );
              yield* telemetryController.stream;
            }(),
            fixedNowMs: nowMs,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Feeder tipped over'), findsOneWidget);
        expect(find.text('Silence alarm'), findsOneWidget);

        // Tap Silence alarm -> enters Silencing… and blocks double-taps.
        await tester.tap(find.text('Silence alarm'));
        await tester.pump();
        await tester.tap(find.text('Silencing…'), warnIfMissed: false);
        await tester.pump();

        expect(commands.silenceCalls, 1);
        expect(find.text('Silencing…'), findsOneWidget);

        // Feeder clears buzzerActive -> button disappears and snackbar confirms.
        telemetryController.add(
          const Telemetry(
            isOnline: true,
            lastSeenAt: nowMs - 3000,
            foodLevelPct: 12,
            waterState: WaterState.ok,
            tiltAlertActive: false,
            buzzerActive: false,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Feeder tipped over'), findsNothing);
        expect(find.text('Silence alarm'), findsNothing);
        expect(find.text('Alarm silenced.'), findsOneWidget);
      },
    );

    testWidgets(
      'Silence alarm handles EXPIRED response cleanly and disables while offline',
      (WidgetTester tester) async {
        final commands = _FakeCommandRepository();
        final configRepo = _FakeConfigRepository(
          initialConfig: const FeederConfig(updatedAt: nowMs),
          initialReportedState: const ReportedState(configSyncedAt: nowMs),
        );
        final telemetryController = StreamController<Telemetry?>.broadcast();
        addTearDown(() {
          configRepo.dispose();
          unawaited(telemetryController.close());
        });

        await tester.pumpWidget(
          _wrapDashboard(
            commands: commands,
            configRepo: configRepo,
            telemetryStream: () async* {
              yield const Telemetry(
                isOnline: true,
                lastSeenAt: nowMs - 5000,
                foodLevelPct: 70,
                waterState: WaterState.ok,
                buzzerActive: true,
              );
              yield* telemetryController.stream;
            }(),
            fixedNowMs: nowMs,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Silence alarm'));
        await tester.pump();
        expect(commands.silenceCalls, 1);

        configRepo.reportedController.add(
          ReportedState(
            configSyncedAt: nowMs,
            lastCommand: LastCommandResult(
              commandId: commands.silenceIds.single,
              status: CommandStatus.expired,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Silence command expired before the feeder received it.'),
          findsOneWidget,
        );
        expect(find.text('Silence alarm'), findsOneWidget);

        // Going offline disables Silence alarm.
        telemetryController.add(
          const Telemetry(
            isOnline: false,
            lastSeenAt: nowMs - 90000,
            foodLevelPct: 70,
            waterState: WaterState.ok,
            buzzerActive: true,
          ),
        );
        await tester.pumpAndSettle();

        final silenceBtn = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Silence alarm'),
        );
        expect(silenceBtn.onPressed, isNull);
      },
    );

    testWidgets(
      'Water FAULT shows troubleshooting guide and runs 2-step off -> sync -> on recovery',
      (WidgetTester tester) async {
        final commands = _FakeCommandRepository();
        final configRepo = _FakeConfigRepository(
          initialConfig: const FeederConfig(
            autoWaterEnabled: true,
            updatedAt: nowMs,
          ),
          initialReportedState: const ReportedState(configSyncedAt: nowMs),
        );
        final telemetryController = StreamController<Telemetry?>.broadcast();
        addTearDown(() {
          configRepo.dispose();
          unawaited(telemetryController.close());
        });

        await tester.pumpWidget(
          _wrapDashboard(
            commands: commands,
            configRepo: configRepo,
            telemetryStream: () async* {
              yield const Telemetry(
                isOnline: true,
                lastSeenAt: nowMs - 5000,
                foodLevelPct: 75,
                waterState: WaterState.fault,
              );
              yield* telemetryController.stream;
            }(),
            fixedNowMs: nowMs,
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Check the reservoir and the water sensor, then resume.'),
          findsOneWidget,
        );
        await tester.scrollUntilVisible(find.text('Resume auto refill'), 200);

        // Tap Resume auto refill -> Step 1 writes autoWaterEnabled=false.
        await tester.tap(find.text('Resume auto refill'));
        await tester.pump();

        expect(configRepo.savedConfigs.length, 1);
        expect(configRepo.savedConfigs[0].autoWaterEnabled, isFalse);
        expect(find.text('Resetting…'), findsOneWidget);

        // Simulate feeder acknowledging Step 1 configSyncedAt == updatedAt.
        configRepo.reportedController.add(
          ReportedState(configSyncedAt: configRepo.lastEchoedUpdatedAt),
        );
        await tester.pumpAndSettle();

        // Step 2 writes autoWaterEnabled=true automatically.
        expect(configRepo.savedConfigs.length, 2);
        expect(configRepo.savedConfigs[1].autoWaterEnabled, isTrue);
        expect(
          find.text('Auto refill resumed — waiting for feeder to clear fault.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Water FAULT recovery times out cleanly after 20s if feeder never syncs Step 1',
      (WidgetTester tester) async {
        final commands = _FakeCommandRepository();
        final configRepo = _FakeConfigRepository(
          initialConfig: const FeederConfig(
            autoWaterEnabled: true,
            updatedAt: nowMs,
          ),
          initialReportedState: const ReportedState(configSyncedAt: nowMs),
        );
        addTearDown(configRepo.dispose);

        await tester.pumpWidget(
          _wrapDashboard(
            commands: commands,
            configRepo: configRepo,
            telemetryStream: Stream<Telemetry?>.value(
              const Telemetry(
                isOnline: true,
                lastSeenAt: nowMs - 5000,
                foodLevelPct: 75,
                waterState: WaterState.fault,
              ),
            ),
            fixedNowMs: nowMs,
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(find.text('Resume auto refill'), 200);
        await tester.tap(find.text('Resume auto refill'));
        await tester.pump();
        expect(find.text('Resetting…'), findsOneWidget);

        // Advance 20 seconds without feeder acknowledging Step 1.
        await tester.pump(const Duration(seconds: 20));
        await tester.pumpAndSettle();

        expect(configRepo.savedConfigs.length, 1);
        expect(find.text('Resume auto refill'), findsOneWidget);
        expect(
          find.text(
            'Feeder did not confirm reset in time. Check connection and try again.',
          ),
          findsOneWidget,
        );
      },
    );
  });
}
