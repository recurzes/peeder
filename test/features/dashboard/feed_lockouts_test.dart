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
import 'package:peeder/features/schedule/domain/feeder_config.dart';
import 'package:peeder/features/schedule/domain/reported_state.dart';
import 'package:peeder/features/schedule/providers/config_providers.dart';

class _FakeCommandRepository implements CommandRepository {
  _FakeCommandRepository({this.onSendManualFeed});

  final List<String> sentDeviceIds = <String>[];
  final List<String> generatedIds = <String>[];
  int _counter = 0;
  Future<String> Function(String deviceId)? onSendManualFeed;

  @override
  Future<String> sendManualFeed(String deviceId) async {
    sentDeviceIds.add(deviceId);
    if (onSendManualFeed != null) {
      final id = await onSendManualFeed!(deviceId);
      generatedIds.add(id);
      return id;
    }
    _counter++;
    final id = 'cmd-test-$_counter';
    generatedIds.add(id);
    return id;
  }

  final List<String> waterDeviceIds = <String>[];

  @override
  Future<String> sendManualWater(String deviceId) async {
    waterDeviceIds.add(deviceId);
    return 'water-test-${waterDeviceIds.length}';
  }

  @override
  Future<String> sendSilenceAlarm(String deviceId) async {
    _counter++;
    return 'silence-test-$_counter';
  }
}

Widget _wrapDashboard({
  required CommandRepository commandRepository,
  required Stream<Telemetry?> telemetryStream,
  required Stream<ReportedState?> reportedStateStream,
  required int fixedNowMs,
  String? deviceId = 'feeder-001',
}) {
  return ProviderScope(
    overrides: [
      boundDeviceIdProvider.overrideWith((ref) => Stream<String?>.value(deviceId)),
      commandRepositoryProvider.overrideWithValue(commandRepository),
      telemetryProvider.overrideWith((ref) => telemetryStream),
      serverTimeOffsetProvider.overrideWith((ref) => Stream<int>.value(0)),
      dashboardClockProvider.overrideWith((ref) => Stream<int>.value(fixedNowMs)),
      desiredConfigProvider.overrideWith(
        (ref) => Stream<FeederConfig>.value(
          const FeederConfig(updatedAt: 1734150000000),
        ),
      ),
      reportedStateProvider.overrideWith((ref) => reportedStateStream),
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
  const onlineTelemetry = Telemetry(
    isOnline: true,
    lastSeenAt: nowMs - 5000,
    foodLevelPct: 80,
    waterState: WaterState.ok,
  );
  const offlineTelemetry = Telemetry(
    isOnline: false,
    lastSeenAt: nowMs - 120000,
    foodLevelPct: 80,
    waterState: WaterState.ok,
  );

  group('generateCommandId', () {
    test('produces unique valid RFC 4122 UUID v4 identifiers', () {
      final uuidPattern = RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      );
      final first = generateCommandId();
      final second = generateCommandId();

      expect(uuidPattern.hasMatch(first), isTrue);
      expect(uuidPattern.hasMatch(second), isTrue);
      expect(first, isNot(second));
    });
  });

  group('Phase 5 Feed Now button & lockouts', () {
    testWidgets('offline lockout disables button and blocks sendManualFeed', (
      WidgetTester tester,
    ) async {
      final commands = _FakeCommandRepository();

      await tester.pumpWidget(
        _wrapDashboard(
          commandRepository: commands,
          telemetryStream: Stream<Telemetry?>.value(offlineTelemetry),
          reportedStateStream: Stream<ReportedState?>.value(
            const ReportedState(configSyncedAt: 1734150000000),
          ),
          fixedNowMs: nowMs,
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('Feeder offline'), 200);
      expect(find.text('Feeder offline'), findsOneWidget);

      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button.onPressed, isNull);

      await tester.tap(find.text('Feeder offline'), warnIfMissed: false);
      await tester.pump();
      expect(commands.sentDeviceIds, isEmpty);
    });

    testWidgets('low food lockout disables button and blocks sendManualFeed', (
      WidgetTester tester,
    ) async {
      final commands = _FakeCommandRepository();

      await tester.pumpWidget(
        _wrapDashboard(
          commandRepository: commands,
          telemetryStream: Stream<Telemetry?>.value(
            onlineTelemetry.copyWith(foodLevelPct: 0),
          ),
          reportedStateStream: Stream<ReportedState?>.value(
            const ReportedState(configSyncedAt: 1734150000000),
          ),
          fixedNowMs: nowMs,
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Food is low. Refill the hopper to feed.'),
        200,
      );
      await tester.tap(find.text('Feed now'), warnIfMissed: false);
      await tester.pump();
      expect(commands.sentDeviceIds, isEmpty);
    });

    testWidgets(
      'pending state blocks double-taps, waits for motorBusy=false, and unlocks on EXECUTED',
      (WidgetTester tester) async {
        final commands = _FakeCommandRepository();
        final reportedController = StreamController<ReportedState?>.broadcast();
        addTearDown(() => unawaited(reportedController.close()));

        await tester.pumpWidget(
          _wrapDashboard(
            commandRepository: commands,
            telemetryStream: Stream<Telemetry?>.value(onlineTelemetry),
            reportedStateStream: () async* {
              yield const ReportedState(configSyncedAt: 1734150000000);
              yield* reportedController.stream;
            }(),
            fixedNowMs: nowMs,
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(find.text('Feed now'), 200);
        expect(find.text('Feed now'), findsOneWidget);

        // Tap once and immediately attempt a second tap.
        await tester.tap(find.text('Feed now'));
        await tester.pump();
        await tester.tap(find.byType(FilledButton), warnIfMissed: false);
        await tester.pump();

        expect(commands.sentDeviceIds, <String>['feeder-001']);
        expect(find.text('Dispensing…'), findsOneWidget);
        expect(find.text('Hang tight, the feeder is turning'), findsOneWidget);

        final disabledButton = tester.widget<FilledButton>(
          find.byType(FilledButton),
        );
        expect(disabledButton.onPressed, isNull);

        // Feeder sets motorBusy=true while executing -> still locked.
        reportedController.add(
          const ReportedState(
            configSyncedAt: 1734150000000,
            motorBusy: true,
          ),
        );
        await tester.pump();
        expect(find.text('Dispensing…'), findsOneWidget);

        // Feeder finishes: motorBusy=false + matching EXECUTED -> unlocks.
        reportedController.add(
          ReportedState(
            configSyncedAt: 1734150000000,
            motorBusy: false,
            lastCommand: LastCommandResult(
              commandId: commands.generatedIds.single,
              status: CommandStatus.executed,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Feed now'), findsOneWidget);
        expect(find.text('Meal dispensed!'), findsWidgets);
      },
    );

    testWidgets(
      'motorBusy lockout disables Feed Now, shows Motor busy chip, and queues LOW water',
      (WidgetTester tester) async {
        final commands = _FakeCommandRepository();

        await tester.pumpWidget(
          _wrapDashboard(
            commandRepository: commands,
            telemetryStream: Stream<Telemetry?>.value(
              onlineTelemetry.copyWith(waterState: WaterState.low),
            ),
            reportedStateStream: Stream<ReportedState?>.value(
              const ReportedState(
                configSyncedAt: 1734150000000,
                motorBusy: true,
              ),
            ),
            fixedNowMs: nowMs,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.text('Motor busy'), findsOneWidget);
        expect(find.text('Queued'), findsOneWidget);
        expect(find.text('Queued until feeding ends'), findsOneWidget);

        await tester.scrollUntilVisible(find.text('Dispensing…'), 200);
        final button = tester.widget<FilledButton>(find.byType(FilledButton));
        expect(button.onPressed, isNull);

        await tester.tap(find.text('Dispensing…'), warnIfMissed: false);
        await tester.pump();
        expect(commands.sentDeviceIds, isEmpty);
      },
    );

    testWidgets('expired command unlocks immediately and shows expiry message', (
      WidgetTester tester,
    ) async {
      final commands = _FakeCommandRepository();
      final reportedController = StreamController<ReportedState?>.broadcast();
      addTearDown(() => unawaited(reportedController.close()));

      await tester.pumpWidget(
        _wrapDashboard(
          commandRepository: commands,
          telemetryStream: Stream<Telemetry?>.value(onlineTelemetry),
          reportedStateStream: () async* {
            yield const ReportedState(configSyncedAt: 1734150000000);
            yield* reportedController.stream;
          }(),
          fixedNowMs: nowMs,
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('Feed now'), 200);
      await tester.tap(find.text('Feed now'));
      await tester.pump();
      expect(find.text('Dispensing…'), findsOneWidget);

      reportedController.add(
        ReportedState(
          configSyncedAt: 1734150000000,
          motorBusy: false,
          lastCommand: LastCommandResult(
            commandId: commands.generatedIds.single,
            status: CommandStatus.expired,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Feed now'), findsOneWidget);
      expect(
        find.text('Command expired before the feeder received it.'),
        findsWidgets,
      );
    });

    testWidgets(
      '35-second failsafe timeout unlocks automatically with no pending timers',
      (WidgetTester tester) async {
        final commands = _FakeCommandRepository();

        await tester.pumpWidget(
          _wrapDashboard(
            commandRepository: commands,
            telemetryStream: Stream<Telemetry?>.value(onlineTelemetry),
            reportedStateStream: Stream<ReportedState?>.value(
              const ReportedState(configSyncedAt: 1734150000000),
            ),
            fixedNowMs: nowMs,
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(find.text('Feed now'), 200);
        await tester.tap(find.text('Feed now'));
        await tester.pump();
        expect(find.text('Dispensing…'), findsOneWidget);

        // Still locked at 34 seconds.
        await tester.pump(const Duration(seconds: 34));
        expect(find.text('Dispensing…'), findsOneWidget);

        // At 35 seconds, safety timer fires and unlocks with timeout feedback.
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();

        expect(find.text('Feed now'), findsOneWidget);
        expect(
          find.text('No response from feeder — command timed out.'),
          findsWidgets,
        );
      },
    );

    testWidgets('write failure unlocks immediately and shows readable error', (
      WidgetTester tester,
    ) async {
      final commands = _FakeCommandRepository(
        onSendManualFeed: (_) async => throw StateError('rtdb write failed'),
      );

      await tester.pumpWidget(
        _wrapDashboard(
          commandRepository: commands,
          telemetryStream: Stream<Telemetry?>.value(onlineTelemetry),
          reportedStateStream: Stream<ReportedState?>.value(
            const ReportedState(configSyncedAt: 1734150000000),
          ),
          fixedNowMs: nowMs,
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('Feed now'), 200);
      await tester.tap(find.text('Feed now'));
      await tester.pumpAndSettle();

      expect(find.text('Feed now'), findsOneWidget);
      expect(
        find.text('Something went wrong. Please try again.'),
        findsWidgets,
      );
    });

    testWidgets(
      'ignores stale unrelated lastCommand IDs and cancels timer cleanly on dispose',
      (WidgetTester tester) async {
        final commands = _FakeCommandRepository();
        final reportedController = StreamController<ReportedState?>.broadcast();
        addTearDown(() => unawaited(reportedController.close()));

        await tester.pumpWidget(
          _wrapDashboard(
            commandRepository: commands,
            telemetryStream: Stream<Telemetry?>.value(onlineTelemetry),
            reportedStateStream: () async* {
              yield const ReportedState(configSyncedAt: 1734150000000);
              yield* reportedController.stream;
            }(),
            fixedNowMs: nowMs,
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(find.text('Feed now'), 200);
        await tester.tap(find.text('Feed now'));
        await tester.pump();
        expect(find.text('Dispensing…'), findsOneWidget);

        // Stale EXECUTED from a previous commandId must NOT unlock the current command.
        reportedController.add(
          const ReportedState(
            configSyncedAt: 1734150000000,
            motorBusy: false,
            lastCommand: LastCommandResult(
              commandId: 'older-command-id',
              status: CommandStatus.executed,
            ),
          ),
        );
        await tester.pump();
        expect(find.text('Dispensing…'), findsOneWidget);

        // Unmount the tree while the 35s timer is active -> no pending timer error.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );
  });

  group('Dispense water button', () {
    final lowTelemetry = onlineTelemetry.copyWith(waterState: WaterState.low);
    const idle = ReportedState(configSyncedAt: nowMs);

    Future<void> expectBlocked(
      WidgetTester tester, {
      required Telemetry telemetry,
      ReportedState reported = idle,
    }) async {
      final commands = _FakeCommandRepository();
      await tester.pumpWidget(
        _wrapDashboard(
          commandRepository: commands,
          telemetryStream: Stream<Telemetry?>.value(telemetry),
          reportedStateStream: Stream<ReportedState?>.value(reported),
          fixedNowMs: nowMs,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final finder = find.byType(OutlinedButton, skipOffstage: false);
      expect(tester.widget<OutlinedButton>(finder).onPressed, isNull);

      // The controller must refuse too, not just the widget.
      final container = ProviderScope.containerOf(
        tester.element(find.byType(DashboardScreen)),
      );
      await container
          .read(dispenseWaterControllerProvider.notifier)
          .triggerFeedNow();
      expect(commands.waterDeviceIds, isEmpty);
    }

    testWidgets('blocked when the bowl is already OK', (tester) async {
      await expectBlocked(tester, telemetry: onlineTelemetry);
    });

    testWidgets('blocked when offline', (tester) async {
      await expectBlocked(
        tester,
        telemetry: offlineTelemetry.copyWith(waterState: WaterState.low),
      );
    });

    testWidgets('blocked while motorBusy', (tester) async {
      await expectBlocked(
        tester,
        telemetry: lowTelemetry,
        reported: const ReportedState(configSyncedAt: nowMs, motorBusy: true),
      );
    });

    testWidgets('feed and water lock each other out while pending', (
      tester,
    ) async {
      final commands = _FakeCommandRepository();
      await tester.pumpWidget(
        _wrapDashboard(
          commandRepository: commands,
          telemetryStream: Stream<Telemetry?>.value(lowTelemetry),
          reportedStateStream: Stream<ReportedState?>.value(idle),
          fixedNowMs: nowMs,
        ),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(DashboardScreen)),
      );
      final feed = container.read(feedNowControllerProvider.notifier);
      final water = container.read(dispenseWaterControllerProvider.notifier);

      await feed.triggerFeedNow();
      await water.triggerFeedNow();
      expect(commands.sentDeviceIds, hasLength(1));
      expect(commands.waterDeviceIds, isEmpty);

      await tester.pump(const Duration(seconds: 36));
      await water.triggerFeedNow();
      await feed.triggerFeedNow();
      expect(commands.waterDeviceIds, hasLength(1));
      expect(commands.sentDeviceIds, hasLength(1));

      await tester.pump(const Duration(seconds: 36));
      await tester.pumpAndSettle();
    });

    for (final (result, message) in [
      (WaterState.ok, 'Water bowl refilled'),
      (WaterState.fault, 'Bowl did not fill. Check the water reservoir.'),
    ]) {
      testWidgets('sends when LOW and reports "$message"', (tester) async {
        final commands = _FakeCommandRepository();
        final telemetry = StreamController<Telemetry?>();
        final reported = StreamController<ReportedState?>();
        addTearDown(() {
          unawaited(telemetry.close());
          unawaited(reported.close());
        });
        telemetry.add(lowTelemetry);
        reported.add(idle);

        await tester.pumpWidget(
          _wrapDashboard(
            commandRepository: commands,
            telemetryStream: telemetry.stream,
            reportedStateStream: reported.stream,
            fixedNowMs: nowMs,
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(find.text('Dispense water'), 100);
        await tester.tap(find.text('Dispense water'));
        await tester.pump();
        expect(commands.waterDeviceIds, <String>['feeder-001']);
        expect(find.text('Refilling…'), findsOneWidget);

        telemetry.add(onlineTelemetry.copyWith(waterState: result));
        await tester.pump();
        await tester.pump();
        reported.add(
          const ReportedState(
            configSyncedAt: nowMs,
            lastCommand: LastCommandResult(
              commandId: 'water-test-1',
              status: CommandStatus.executed,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text(message), findsWidgets);
      });
    }
  });
}
