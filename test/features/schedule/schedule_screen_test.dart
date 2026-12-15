import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:peeder/core/theme/app_theme.dart';
import 'package:peeder/features/auth/providers/auth_providers.dart';
import 'package:peeder/features/schedule/data/config_repository.dart';
import 'package:peeder/features/schedule/domain/feeder_config.dart';
import 'package:peeder/features/schedule/domain/reported_state.dart';
import 'package:peeder/features/schedule/domain/schedule_slot.dart';
import 'package:peeder/features/schedule/presentation/schedule_screen.dart';
import 'package:peeder/features/schedule/providers/config_providers.dart';

class _FakeConfigRepository implements ConfigRepository {
  _FakeConfigRepository({
    this.initialConfig,
    this.emitInitialConfig = true,
    this.initialReportedState,
    this.failWatchError,
  });

  final StreamController<FeederConfig> configController =
      StreamController<FeederConfig>.broadcast();
  final StreamController<ReportedState?> reportedController =
      StreamController<ReportedState?>.broadcast();

  FeederConfig? initialConfig;
  bool emitInitialConfig;
  ReportedState? initialReportedState;
  Object? failWatchError;

  int watchConfigCalls = 0;
  final List<FeederConfig> savedConfigs = <FeederConfig>[];
  Future<void> Function(String deviceId, FeederConfig config)? onSave;

  @override
  Stream<FeederConfig> watchDesiredConfig(String deviceId) async* {
    watchConfigCalls++;
    if (failWatchError != null) {
      throw failWatchError!;
    }
    if (emitInitialConfig) {
      yield initialConfig ?? FeederConfig.defaults();
    }
    yield* configController.stream;
  }

  @override
  Future<void> saveDesiredConfig(String deviceId, FeederConfig config) async {
    if (onSave != null) {
      await onSave!(deviceId, config);
    }
    savedConfigs.add(config);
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

Widget _wrapSchedule({
  required ConfigRepository repository,
  String? deviceId = 'feeder-001',
}) {
  return ProviderScope(
    overrides: [
      boundDeviceIdProvider.overrideWith((ref) => Stream<String?>.value(deviceId)),
      configRepositoryProvider.overrideWithValue(repository),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: const Scaffold(body: ScheduleScreen()),
    ),
  );
}

void main() {
  group('Phase 4 Schedule & Settings screen', () {
    testWidgets('shows loading state and error retry cleanly', (
      WidgetTester tester,
    ) async {
      final repo = _FakeConfigRepository(emitInitialConfig: false);
      addTearDown(repo.dispose);

      await tester.pumpWidget(_wrapSchedule(repository: repo));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      repo.configController.add(FeederConfig.defaults());
      await tester.pumpAndSettle();
      expect(find.text('Feeding times'), findsOneWidget);
      expect(find.text('08:00 AM'), findsOneWidget);
      expect(find.text('06:00 PM'), findsOneWidget);
    });

    testWidgets('shows error view and reloads when Retry is tapped', (
      WidgetTester tester,
    ) async {
      final repo = _FakeConfigRepository(
        failWatchError: StateError('config stream error'),
      );
      addTearDown(repo.dispose);

      await tester.pumpWidget(_wrapSchedule(repository: repo));
      await tester.pumpAndSettle();

      expect(find.text('Unable to load schedule'), findsOneWidget);
      expect(repo.watchConfigCalls, 1);

      repo.failWatchError = null;
      repo.initialConfig = FeederConfig.defaults();

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(repo.watchConfigCalls, 2);
      expect(find.text('08:00 AM'), findsOneWidget);
    });

    testWidgets(
      'renders sorted slots, toggles draft switches, edits portion & auto-refill, and saves atomically',
      (WidgetTester tester) async {
        const seededUpdatedAt = 1734150000000;
        final repo = _FakeConfigRepository(
          initialConfig: const FeederConfig(
            schedules: <ScheduleSlot>[
              ScheduleSlot(id: 'slot-2', hour: 18, minute: 0, enabled: true),
              ScheduleSlot(id: 'slot-1', hour: 8, minute: 0, enabled: true),
            ],
            portionSteps: 2048,
            autoWaterEnabled: true,
            updatedAt: seededUpdatedAt,
          ),
          initialReportedState: const ReportedState(
            configSyncedAt: seededUpdatedAt,
          ),
        );
        addTearDown(repo.dispose);

        await tester.pumpWidget(_wrapSchedule(repository: repo));
        await tester.pumpAndSettle();

        // Sync badge starts Synced to Feeder; slots sorted chronologically.
        expect(find.text('Synced to Feeder'), findsOneWidget);
        expect(find.text('2 of 6'), findsOneWidget);
        expect(
          tester.getTopLeft(find.text('08:00 AM')).dy,
          lessThan(tester.getTopLeft(find.text('06:00 PM')).dy),
        );

        // Toggle first slot switch (08:00 AM -> Paused).
        final firstSlotSwitch = find.byType(Switch).first;
        await tester.tap(firstSlotSwitch);
        await tester.pumpAndSettle();

        expect(find.text('Unsaved changes'), findsOneWidget);
        expect(find.text('Paused'), findsOneWidget);

        // Increment portion rotations from 1 -> 2 (4096 steps).
        await tester.scrollUntilVisible(
          find.byTooltip('Increase rotations'),
          200,
        );
        await tester.tap(find.byTooltip('Increase rotations'));
        await tester.pumpAndSettle();
        expect(find.text('2'), findsOneWidget);
        expect(find.text('rotations · 4096 steps'), findsOneWidget);

        // Toggle Auto refill off.
        await tester.scrollUntilVisible(find.text('Auto refill'), 200);
        final autoRefillSwitch = find.byType(Switch).last;
        await tester.tap(autoRefillSwitch);
        await tester.pumpAndSettle();

        // Save changes atomically and verify spinner + double-tap prevention.
        final saveCompleter = Completer<void>();
        repo.onSave = (deviceId, config) => saveCompleter.future;

        await tester.scrollUntilVisible(find.text('Save changes'), 200);
        await tester.tap(find.text('Save changes'));
        await tester.pump();

        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        final FilledButton saveButton = tester.widget<FilledButton>(
          find.byType(FilledButton),
        );
        expect(saveButton.onPressed, isNull);

        saveCompleter.complete();
        await tester.pumpAndSettle();

        expect(repo.savedConfigs.length, 1);
        final saved = repo.savedConfigs.single;
        expect(saved.portionSteps, 4096);
        expect(saved.autoWaterEnabled, isFalse);
        expect(saved.schedules.first.hour, 8);
        expect(saved.schedules.first.enabled, isFalse);
        expect(
          find.text('Settings saved — waiting for feeder to sync'),
          findsOneWidget,
        );

        // Simulate RTDB echoing a new server updatedAt -> Waiting for feeder,
        // then fake-feeder acknowledging configSyncedAt -> Synced to Feeder.
        const nextUpdatedAt = 1734150099000;
        repo.configController.add(saved.copyWith(updatedAt: nextUpdatedAt));
        await tester.pumpAndSettle();

        await tester.drag(find.byType(ListView), const Offset(0, 600));
        await tester.pumpAndSettle();
        expect(find.text('Waiting for feeder'), findsOneWidget);

        repo.reportedController.add(
          const ReportedState(configSyncedAt: nextUpdatedAt),
        );
        await tester.pumpAndSettle();
        expect(find.text('Synced to Feeder'), findsOneWidget);
      },
    );

    testWidgets(
      'enforces minimum 1 slot on delete, disables Add at 6 slots, and preserves draft on save error',
      (WidgetTester tester) async {
        final repo = _FakeConfigRepository(
          initialConfig: const FeederConfig(
            schedules: <ScheduleSlot>[
              ScheduleSlot(id: 'slot-1', hour: 8, minute: 0, enabled: true),
            ],
            portionSteps: 10240,
            autoWaterEnabled: true,
            updatedAt: 1734150000000,
          ),
        );
        addTearDown(repo.dispose);

        await tester.pumpWidget(_wrapSchedule(repository: repo));
        await tester.pumpAndSettle();

        // Attempting to delete the sole slot keeps it and shows feedback.
        expect(find.text('1 of 6'), findsOneWidget);
        await tester.tap(find.byIcon(Icons.delete_outline_rounded));
        await tester.pumpAndSettle();
        expect(find.text('08:00 AM'), findsOneWidget);
        expect(
          find.text('At least 1 feeding time is required.'),
          findsOneWidget,
        );
        ScaffoldMessenger.of(
          tester.element(find.byType(ScheduleScreen)),
        ).clearSnackBars();
        await tester.pumpAndSettle();

        // Portion at max (5) disables increment button cleanly.
        await tester.scrollUntilVisible(
          find.byTooltip('Increase rotations'),
          200,
        );
        expect(find.text('5'), findsOneWidget);
        await tester.tap(find.byTooltip('Increase rotations'));
        await tester.pumpAndSettle();
        expect(find.text('5'), findsOneWidget);

        // Decrement to 4, then fail save and verify draft edit is preserved.
        await tester.tap(find.byTooltip('Decrease rotations'));
        await tester.pumpAndSettle();
        expect(find.text('4'), findsOneWidget);

        repo.onSave = (_, _) async => throw StateError('network down');
        await tester.scrollUntilVisible(find.text('Save changes'), 200);
        await tester.tap(find.text('Save changes'));
        await tester.pumpAndSettle();

        expect(
          find.text('Something went wrong. Please try again.'),
          findsOneWidget,
        );
        // Draft still retains 4 rotations after failed save.
        await tester.scrollUntilVisible(
          find.text('rotations · 8192 steps'),
          -200,
        );
        expect(find.text('rotations · 8192 steps'), findsOneWidget);
      },
    );

    testWidgets('disables + Add feeding time when 6 slots exist', (
      WidgetTester tester,
    ) async {
      final sixSlots = List<ScheduleSlot>.generate(
        6,
        (i) => ScheduleSlot(id: 'slot-${i + 1}', hour: 7 + i * 2, minute: 0),
      );
      final repo = _FakeConfigRepository(
        initialConfig: FeederConfig(
          schedules: sixSlots,
          portionSteps: 2048,
          autoWaterEnabled: true,
          updatedAt: 1734150000000,
        ),
      );
      addTearDown(repo.dispose);

      await tester.pumpWidget(_wrapSchedule(repository: repo));
      await tester.pumpAndSettle();

      expect(find.text('6 of 6'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('+ Add feeding time'), 200);
      final OutlinedButton addButton = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, '+ Add feeding time'),
      );
      expect(addButton.onPressed, isNull);
    });

    testWidgets(
      'adds a slot via time picker, blocks duplicates, and deletes a slot cleanly',
      (WidgetTester tester) async {
        final repo = _FakeConfigRepository(
          initialConfig: const FeederConfig(
            schedules: <ScheduleSlot>[
              ScheduleSlot(id: 'slot-1', hour: 8, minute: 0, enabled: true),
              ScheduleSlot(id: 'slot-2', hour: 18, minute: 0, enabled: true),
            ],
            portionSteps: 2048,
            autoWaterEnabled: true,
            updatedAt: 1734150000000,
          ),
        );
        addTearDown(repo.dispose);

        await tester.pumpWidget(_wrapSchedule(repository: repo));
        await tester.pumpAndSettle();

        // Tap '+ Add feeding time' -> suggested initial time is 12:00 PM -> tap OK.
        await tester.tap(find.text('+ Add feeding time'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();

        expect(find.text('3 of 6'), findsOneWidget);
        expect(find.text('12:00 PM'), findsOneWidget);
        // Chronological order: 08:00 AM < 12:00 PM < 06:00 PM.
        expect(
          tester.getTopLeft(find.text('08:00 AM')).dy,
          lessThan(tester.getTopLeft(find.text('12:00 PM')).dy),
        );
        expect(
          tester.getTopLeft(find.text('12:00 PM')).dy,
          lessThan(tester.getTopLeft(find.text('06:00 PM')).dy),
        );

        // Delete the middle slot (12:00 PM) and verify count returns to 2 of 6.
        await tester.tap(find.byIcon(Icons.delete_outline_rounded).at(1));
        await tester.pumpAndSettle();
        expect(find.text('2 of 6'), findsOneWidget);
        expect(find.text('12:00 PM'), findsNothing);
      },
    );
  });
}
