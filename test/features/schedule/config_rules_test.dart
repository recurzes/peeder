import 'package:flutter_test/flutter_test.dart';
import 'package:peeder/features/schedule/domain/feeder_config.dart';
import 'package:peeder/features/schedule/domain/reported_state.dart';
import 'package:peeder/features/schedule/domain/schedule_slot.dart';
import 'package:peeder/features/schedule/domain/schedule_validation.dart';

void main() {
  group('ScheduleSlot parsing, formatting & serialization', () {
    test('parses valid maps and serializes back to canonical camelCase', () {
      final slot = ScheduleSlot.fromMap(const <Object?, Object?>{
        'id': 'slot-1',
        'hour': 8,
        'minute': 5,
        'enabled': true,
      });

      expect(slot.id, 'slot-1');
      expect(slot.hour, 8);
      expect(slot.minute, 5);
      expect(slot.enabled, isTrue);
      expect(slot.format12Hour(), '08:05 AM');
      expect(slot.toMap(), <String, Object?>{
        'id': 'slot-1',
        'hour': 8,
        'minute': 5,
        'enabled': true,
      });
    });

    test('formats 12-hour boundary times accurately', () {
      expect(
        const ScheduleSlot(id: 'a', hour: 0, minute: 0).format12Hour(),
        '12:00 AM',
      );
      expect(
        const ScheduleSlot(id: 'b', hour: 12, minute: 0).format12Hour(),
        '12:00 PM',
      );
      expect(
        const ScheduleSlot(id: 'c', hour: 18, minute: 30).format12Hour(),
        '06:30 PM',
      );
      expect(
        const ScheduleSlot(id: 'd', hour: 23, minute: 59).format12Hour(),
        '11:59 PM',
      );
    });

    test('clamps out-of-range fields and applies safe defaults', () {
      final slot = ScheduleSlot.fromMap(
        const <Object?, Object?>{
          'id': '   ',
          'hour': 99,
          'minute': -4,
        },
        fallbackId: 'slot-fallback',
      );

      expect(slot.id, 'slot-fallback');
      expect(slot.hour, 23);
      expect(slot.minute, 0);
      expect(slot.enabled, isTrue);
    });
  });

  group('FeederConfig parsing (RTDB List & Map quirks)', () {
    test('parses schedules from RTDB List containing null holes', () {
      final config = FeederConfig.fromMap(<Object?, Object?>{
        'schedules': <Object?>[
          null,
          <Object?, Object?>{
            'id': 'slot-2',
            'hour': 18,
            'minute': 0,
            'enabled': false,
          },
          <Object?, Object?>{
            'id': 'slot-1',
            'hour': 8,
            'minute': 0,
            'enabled': true,
          },
          'corrupt-entry',
        ],
        'portionSteps': 4096,
        'autoWaterEnabled': false,
        'updatedAt': 1734150000000,
      });

      expect(config.schedules.length, 2);
      expect(config.sortedSchedules.first.id, 'slot-1');
      expect(config.sortedSchedules.last.id, 'slot-2');
      expect(config.portionSteps, 4096);
      expect(config.rotations, 2);
      expect(config.autoWaterEnabled, isFalse);
      expect(config.updatedAt, 1734150000000);
    });

    test('parses schedules from RTDB Map with stringified integer keys', () {
      final config = FeederConfig.fromMap(<Object?, Object?>{
        'schedules': <Object?, Object?>{
          '1': <Object?, Object?>{
            'id': 'slot-b',
            'hour': 18,
            'minute': 30,
            'enabled': true,
          },
          '0': <Object?, Object?>{
            'id': 'slot-a',
            'hour': 7,
            'minute': 15,
            'enabled': true,
          },
          '2': null,
        },
        'portionSteps': 6144.0,
        'autoWaterEnabled': true,
        'updatedAt': 1734150001000,
      });

      expect(config.schedules.length, 2);
      expect(config.schedules[0].id, 'slot-a');
      expect(config.schedules[1].id, 'slot-b');
      expect(config.portionSteps, 6144);
      expect(config.rotations, 3);
    });

    test('handles empty map with safe defaults', () {
      final config = FeederConfig.fromMap(const <Object?, Object?>{});
      expect(config.schedules, isEmpty);
      expect(config.portionSteps, 2048);
      expect(config.rotations, 1);
      expect(config.autoWaterEnabled, isTrue);
      expect(config.updatedAt, 0);
    });
  });

  group('Portion rotations & steps conversion (1–5)', () {
    test('converts rotations to steps and back accurately', () {
      expect(stepsFromRotations(1), 2048);
      expect(stepsFromRotations(2), 4096);
      expect(stepsFromRotations(3), 6144);
      expect(stepsFromRotations(4), 8192);
      expect(stepsFromRotations(5), 10240);

      expect(rotationsFromSteps(2048), 1);
      expect(rotationsFromSteps(4096), 2);
      expect(rotationsFromSteps(10240), 5);
    });

    test('clamps out-of-range rotations and steps cleanly', () {
      expect(stepsFromRotations(0), 2048);
      expect(stepsFromRotations(-3), 2048);
      expect(stepsFromRotations(6), 10240);

      expect(rotationsFromSteps(0), 1);
      expect(rotationsFromSteps(99999), 5);

      expect(isValidRotations(0), isFalse);
      expect(isValidRotations(1), isTrue);
      expect(isValidRotations(5), isTrue);
      expect(isValidRotations(6), isFalse);

      expect(isValidPortionSteps(2047), isFalse);
      expect(isValidPortionSteps(2048), isTrue);
      expect(isValidPortionSteps(10240), isTrue);
      expect(isValidPortionSteps(10241), isFalse);
    });
  });

  group('Schedule validation rules (1–6 slots & duplicate blocking)', () {
    const slot8 = ScheduleSlot(id: 'slot-1', hour: 8, minute: 0);
    const slot18 = ScheduleSlot(id: 'slot-2', hour: 18, minute: 0);

    test('detects duplicate times on add and allows editing same slot', () {
      const slots = <ScheduleSlot>[slot8, slot18];
      expect(hasDuplicateTime(slots, hour: 8, minute: 0), isTrue);
      expect(hasDuplicateTime(slots, hour: 12, minute: 30), isFalse);
      expect(
        hasDuplicateTime(
          slots,
          hour: 8,
          minute: 0,
          excludeSlotId: 'slot-1',
        ),
        isFalse,
      );
      expect(
        hasDuplicateTime(
          slots,
          hour: 18,
          minute: 0,
          excludeSlotId: 'slot-1',
        ),
        isTrue,
      );
    });

    test('enforces 1–6 slot count limits and rejects invalid configs', () {
      expect(canDeleteSlot(const <ScheduleSlot>[slot8]), isFalse);
      expect(canDeleteSlot(const <ScheduleSlot>[slot8, slot18]), isTrue);

      final sixSlots = List<ScheduleSlot>.generate(
        6,
        (i) => ScheduleSlot(id: 'slot-${i + 1}', hour: 7 + i * 2, minute: 0),
      );
      expect(canAddSlot(sixSlots), isFalse);
      expect(validateSchedules(sixSlots), isNull);

      final sevenSlots = <ScheduleSlot>[
        ...sixSlots,
        const ScheduleSlot(id: 'slot-7', hour: 21, minute: 0),
      ];
      expect(validateSchedules(sevenSlots), isNotNull);
      expect(validateSchedules(const <ScheduleSlot>[]), isNotNull);

      expect(
        validateConfig(
          const FeederConfig(
            schedules: <ScheduleSlot>[slot8, slot18],
            portionSteps: 4096,
          ),
        ),
        isNull,
      );
      expect(
        validateConfig(
          const FeederConfig(
            schedules: <ScheduleSlot>[slot8],
            portionSteps: 1000,
          ),
        ),
        isNotNull,
      );
      expect(
        validateConfig(
          const FeederConfig(
            schedules: <ScheduleSlot>[
              ScheduleSlot(id: 'a', hour: 8, minute: 0),
              ScheduleSlot(id: 'b', hour: 8, minute: 0),
            ],
            portionSteps: 2048,
          ),
        ),
        isNotNull,
      );
    });
  });

  group('ReportedState & config sync handshake', () {
    test('parses ReportedState fields cleanly', () {
      final reported = ReportedState.fromMap(const <Object?, Object?>{
        'configSyncedAt': 1734150000000,
        'rtcTimeIso': '2026-12-15T08:00:00',
        'motorBusy': true,
        'lastCommand': <Object?, Object?>{
          'commandId': 'cmd-001',
          'status': 'EXECUTED',
        },
      });

      expect(reported.configSyncedAt, 1734150000000);
      expect(reported.rtcTimeIso, '2026-12-15T08:00:00');
      expect(reported.motorBusy, isTrue);
      expect(reported.lastCommand?.commandId, 'cmd-001');
      expect(reported.lastCommand?.status, CommandStatus.executed);
      expect(reported.lastCommand?.isExecuted, isTrue);

      expect(CommandStatus.fromWire('EXECUTED'), CommandStatus.executed);
      expect(CommandStatus.fromWire(' expired '), CommandStatus.expired);
      expect(CommandStatus.fromWire('OTHER'), CommandStatus.unknown);
      expect(CommandStatus.fromWire(null), CommandStatus.unknown);
    });

    test('evaluates isConfigSynced strictly', () {
      expect(
        isConfigSynced(
          desiredUpdatedAt: 1734150000000,
          reportedConfigSyncedAt: 1734150000000,
        ),
        isTrue,
      );
      expect(
        isConfigSynced(
          desiredUpdatedAt: 1734150000000,
          reportedConfigSyncedAt: 1734149999999,
        ),
        isFalse,
      );
      expect(
        isConfigSynced(
          desiredUpdatedAt: 1734150000000,
          reportedConfigSyncedAt: null,
        ),
        isFalse,
      );
      expect(
        isConfigSynced(
          desiredUpdatedAt: 0,
          reportedConfigSyncedAt: 0,
        ),
        isFalse,
      );
    });
  });

  group('Phase 8 config-rules edge cases (numeric types & round-trip)', () {
    test('parses double and string numeric fields defensively', () {
      final slot = ScheduleSlot.fromMap(const <Object?, Object?>{
        'id': 'slot-str',
        'hour': '7',
        'minute': 30.0,
        'enabled': false,
      });
      expect(slot.hour, 7);
      expect(slot.minute, 30);
      expect(slot.enabled, isFalse);

      final config = FeederConfig.fromMap(const <Object?, Object?>{
        'schedules': <Object?>[
          <Object?, Object?>{
            'id': 'slot-1',
            'hour': 8.0,
            'minute': '15',
            'enabled': true,
          },
        ],
        'portionSteps': '4096',
        'autoWaterEnabled': true,
        'updatedAt': 1734150000000.0,
      });
      expect(config.schedules.single.hour, 8);
      expect(config.schedules.single.minute, 15);
      expect(config.portionSteps, 4096);
      expect(config.rotations, 2);
      expect(config.updatedAt, 1734150000000);
    });

    test('round-trips every valid rotation (1..5) through steps and back', () {
      for (var rotations = minRotations; rotations <= maxRotations; rotations++) {
        final steps = stepsFromRotations(rotations);
        expect(isValidPortionSteps(steps), isTrue);
        expect(rotationsFromSteps(steps), rotations);
      }
    });
  });
}
