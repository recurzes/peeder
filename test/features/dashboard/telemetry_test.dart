import 'package:flutter_test/flutter_test.dart';
import 'package:peeder/features/dashboard/domain/telemetry.dart';

void main() {
  group('WaterState.fromWire', () {
    test('parses all known wire values and falls back safely to unknown', () {
      expect(WaterState.fromWire('OK'), WaterState.ok);
      expect(WaterState.fromWire('low'), WaterState.low);
      expect(WaterState.fromWire(' REFILLING '), WaterState.refilling);
      expect(WaterState.fromWire('FAULT'), WaterState.fault);
      expect(WaterState.fromWire('SOMETHING_NEW'), WaterState.unknown);
      expect(WaterState.fromWire(null), WaterState.unknown);
      expect(WaterState.fromWire(123), WaterState.unknown);
    });
  });

  group('Telemetry.fromMap', () {
    test('parses a complete RTDB map accurately', () {
      final telemetry = Telemetry.fromMap(<Object?, Object?>{
        'isOnline': true,
        'lastSeenAt': 1734150000000,
        'foodLevelPct': 85,
        'foodDistanceCm': 6.5,
        'waterState': 'OK',
        'waterRawAdc': 2400,
        'tiltAlertActive': false,
        'buzzerActive': true,
      });

      expect(telemetry.isOnline, isTrue);
      expect(telemetry.lastSeenAt, 1734150000000);
      expect(telemetry.foodLevelPct, 85);
      expect(telemetry.foodDistanceCm, 6.5);
      expect(telemetry.waterState, WaterState.ok);
      expect(telemetry.waterRawAdc, 2400);
      expect(telemetry.tiltAlertActive, isFalse);
      expect(telemetry.buzzerActive, isTrue);
      expect(telemetry.isLowFood, isFalse);
    });

    test('handles missing, null, double, and out-of-range fields defensively', () {
      final empty = Telemetry.fromMap(const <Object?, Object?>{});
      expect(empty.isOnline, isFalse);
      expect(empty.lastSeenAt, 0);
      expect(empty.foodLevelPct, 0);
      expect(empty.waterState, WaterState.unknown);
      expect(empty.isLowFood, isTrue);

      final clampedHigh = Telemetry.fromMap(const <Object?, Object?>{
        'foodLevelPct': 142.8,
        'foodDistanceCm': 4,
      });
      expect(clampedHigh.foodLevelPct, 100);
      expect(clampedHigh.foodDistanceCm, 4.0);

      final clampedLow = Telemetry.fromMap(const <Object?, Object?>{
        'foodLevelPct': -5,
      });
      expect(clampedLow.foodLevelPct, 0);
    });

    test('evaluates low-food threshold strictly below 15%', () {
      expect(const Telemetry(foodLevelPct: 14).isLowFood, isTrue);
      expect(const Telemetry(foodLevelPct: 15).isLowFood, isFalse);
    });
  });

  group('isTelemetryOnline', () {
    const baseTime = 1734150000000;

    test('returns true when online and heartbeat is within 45s', () {
      const telemetry = Telemetry(isOnline: true, lastSeenAt: baseTime);
      expect(
        isTelemetryOnline(telemetry: telemetry, nowMs: baseTime + 15000),
        isTrue,
      );
      expect(
        isTelemetryOnline(telemetry: telemetry, nowMs: baseTime + 45000),
        isTrue,
      );
    });

    test('returns false when telemetry is missing, offline, or stale > 45s', () {
      expect(isTelemetryOnline(telemetry: null, nowMs: baseTime), isFalse);
      expect(
        isTelemetryOnline(
          telemetry: const Telemetry(isOnline: false, lastSeenAt: baseTime),
          nowMs: baseTime + 5000,
        ),
        isFalse,
      );
      expect(
        isTelemetryOnline(
          telemetry: const Telemetry(isOnline: true, lastSeenAt: 0),
          nowMs: baseTime,
        ),
        isFalse,
      );
      expect(
        isTelemetryOnline(
          telemetry: const Telemetry(isOnline: true, lastSeenAt: baseTime),
          nowMs: baseTime + 45001,
        ),
        isFalse,
      );
    });

    test('adjusts phone clock skew using serverTimeOffsetMs', () {
      // Phone clock is 2 minutes ahead of Firebase server -> offset is -120_000ms.
      const telemetry = Telemetry(isOnline: true, lastSeenAt: baseTime);
      const phoneNowAhead = baseTime + 130000;

      // Without offset it looks stale (130s old); with -120s offset it is 10s old.
      expect(
        isTelemetryOnline(telemetry: telemetry, nowMs: phoneNowAhead),
        isFalse,
      );
      expect(
        isTelemetryOnline(
          telemetry: telemetry,
          nowMs: phoneNowAhead,
          serverTimeOffsetMs: -120000,
        ),
        isTrue,
      );
    });
  });

  group('formatOfflineChipLabel', () {
    const baseTime = 1734150000000;

    test('formats missing, sub-minute, minute, hour, and day durations', () {
      expect(
        formatOfflineChipLabel(lastSeenAtMs: null, nowMs: baseTime),
        'Offline',
      );
      expect(
        formatOfflineChipLabel(lastSeenAtMs: baseTime, nowMs: baseTime + 50000),
        'Offline · <1 min',
      );
      expect(
        formatOfflineChipLabel(
          lastSeenAtMs: baseTime,
          nowMs: baseTime + 4 * 60000,
        ),
        'Offline · 4 min',
      );
      expect(
        formatOfflineChipLabel(
          lastSeenAtMs: baseTime,
          nowMs: baseTime + 2 * 3600000,
        ),
        'Offline · 2 hr',
      );
      expect(
        formatOfflineChipLabel(
          lastSeenAtMs: baseTime,
          nowMs: baseTime + 3 * 86400000,
        ),
        'Offline · 3 d',
      );
    });
  });
}
