import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peeder/core/observability/crash_reporting.dart';

void main() {
  group('CrashReporting.installHandlers', () {
    late FlutterExceptionHandler? originalFlutterOnError;
    late ErrorCallback? originalPlatformOnError;

    setUp(() {
      originalFlutterOnError = FlutterError.onError;
      originalPlatformOnError = PlatformDispatcher.instance.onError;
    });

    tearDown(() {
      FlutterError.onError = originalFlutterOnError;
      PlatformDispatcher.instance.onError = originalPlatformOnError;
    });

    test('forwards FlutterError and PlatformDispatcher errors as fatal', () {
      final flutterErrors = <FlutterErrorDetails>[];
      final platformErrors = <(Object, StackTrace, bool)>[];

      CrashReporting.installHandlers(
        recordFlutterFatalError: (details) async {
          flutterErrors.add(details);
        },
        recordPlatformError: (error, stack, {bool fatal = true}) async {
          platformErrors.add((error, stack, fatal));
        },
      );

      final details = FlutterErrorDetails(
        exception: StateError('widget crash'),
      );
      FlutterError.onError!(details);
      expect(flutterErrors, hasLength(1));
      expect(flutterErrors.single.exception, isA<StateError>());

      final stack = StackTrace.current;
      final handled = PlatformDispatcher.instance.onError!(
        ArgumentError('async crash'),
        stack,
      );
      expect(handled, isTrue);
      expect(platformErrors, hasLength(1));
      expect(platformErrors.single.$1, isA<ArgumentError>());
      expect(platformErrors.single.$2, stack);
      expect(platformErrors.single.$3, isTrue);
    });
  });
}
