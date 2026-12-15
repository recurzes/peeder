import 'dart:async';

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

typedef FlutterErrorRecorder = Future<void> Function(FlutterErrorDetails details);
typedef PlatformErrorRecorder =
    Future<void> Function(Object error, StackTrace stack, {bool fatal});

/// Wires global Flutter and asynchronous platform error handlers into Firebase
/// Crashlytics per `notes/backend-spec/phase-8-ship/46-chore-crashlytics.md`.
abstract final class CrashReporting {
  /// Installs `FlutterError.onError` and `PlatformDispatcher.instance.onError`
  /// backed by [FirebaseCrashlytics.instance].
  static Future<void> installCrashlytics({
    FirebaseCrashlytics? crashlytics,
  }) async {
    final instance = crashlytics ?? FirebaseCrashlytics.instance;
    await instance.setCrashlyticsCollectionEnabled(!kDebugMode);
    installHandlers(
      recordFlutterFatalError: instance.recordFlutterFatalError,
      recordPlatformError: (error, stack, {bool fatal = true}) =>
          instance.recordError(error, stack, fatal: fatal),
    );
  }

  /// Installs global error handlers using injectable recorders (also used in
  /// unit tests).
  static void installHandlers({
    required FlutterErrorRecorder recordFlutterFatalError,
    required PlatformErrorRecorder recordPlatformError,
  }) {
    FlutterError.onError = (FlutterErrorDetails details) {
      unawaited(recordFlutterFatalError(details));
    };

    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      unawaited(recordPlatformError(error, stack, fatal: true));
      return true;
    };
  }
}
