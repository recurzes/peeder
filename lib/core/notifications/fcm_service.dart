import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../widgets/app_shell.dart';

/// Normalized notification payload extracted from an FCM [RemoteMessage].
@immutable
class PushNotificationPayload {
  const PushNotificationPayload({
    this.title,
    this.body,
    this.data = const <String, dynamic>{},
  });

  factory PushNotificationPayload.fromRemoteMessage(RemoteMessage message) {
    return PushNotificationPayload(
      title: message.notification?.title,
      body: message.notification?.body,
      data: message.data,
    );
  }

  final String? title;
  final String? body;
  final Map<String, dynamic> data;
}

/// Maps FCM `data['route']` to the corresponding [AppTabIndex], or `null` if
/// no recognized route is present.
int? tabIndexForPushRoute(Map<String, dynamic> data) {
  final rawRoute = data['route']?.toString().trim().toLowerCase();
  return switch (rawRoute) {
    'home' => AppTabIndex.home,
    'schedule' => AppTabIndex.schedule,
    'history' => AppTabIndex.history,
    _ => null,
  };
}

/// Thin testable abstraction over [FirebaseMessaging].
abstract class PushMessagingClient {
  Future<void> requestPermission();
  Future<String?> getToken();
  Future<void> deleteToken();
  Stream<String> get onTokenRefresh;
  Future<PushNotificationPayload?> getInitialMessage();
  Stream<PushNotificationPayload> get onMessageOpenedApp;
  Stream<PushNotificationPayload> get onMessage;
}

/// Production [PushMessagingClient] backed by [FirebaseMessaging].
class FirebaseMessagingClient implements PushMessagingClient {
  FirebaseMessagingClient(this._messaging);

  final FirebaseMessaging _messaging;

  @override
  Future<void> requestPermission() async {
    await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
  }

  // Standard FCM registration token APIs are required for Firebase Console
  // Messaging composer and Admin SDK `messaging.send({ token })` (FID-based
  // `register()` is disabled by default on Android and returns FIDs instead).
  @override
  // ignore: deprecated_member_use
  Future<String?> getToken() => _messaging.getToken();

  @override
  // ignore: deprecated_member_use
  Future<void> deleteToken() => _messaging.deleteToken();

  @override
  // ignore: deprecated_member_use
  Stream<String> get onTokenRefresh => _messaging.onTokenRefresh;

  @override
  Future<PushNotificationPayload?> getInitialMessage() async {
    final message = await _messaging.getInitialMessage();
    if (message == null) {
      return null;
    }
    return PushNotificationPayload.fromRemoteMessage(message);
  }

  @override
  Stream<PushNotificationPayload> get onMessageOpenedApp => FirebaseMessaging
      .onMessageOpenedApp
      .map(PushNotificationPayload.fromRemoteMessage);

  @override
  Stream<PushNotificationPayload> get onMessage =>
      FirebaseMessaging.onMessage.map(PushNotificationPayload.fromRemoteMessage);
}

/// Safe no-op client used when Firebase has not been initialized (e.g., local
/// placeholder configuration or unit/widget tests without FCM overrides).
class NoopPushMessagingClient implements PushMessagingClient {
  const NoopPushMessagingClient();

  @override
  Future<void> requestPermission() async {}

  @override
  Future<String?> getToken() async => null;

  @override
  Future<void> deleteToken() async {}

  @override
  Stream<String> get onTokenRefresh => const Stream<String>.empty();

  @override
  Future<PushNotificationPayload?> getInitialMessage() async => null;

  @override
  Stream<PushNotificationPayload> get onMessageOpenedApp =>
      const Stream<PushNotificationPayload>.empty();

  @override
  Stream<PushNotificationPayload> get onMessage =>
      const Stream<PushNotificationPayload>.empty();
}

/// Coordinates Android 13+ notification permissions, `/users/{uid}/fcmToken`
/// synchronization & refresh, pre-sign-out token cleanup, and push tap routing
/// across background and terminated states.
class FcmService {
  FcmService({
    required this.messagingClient,
    required this._saveFcmToken,
    required this._clearFcmToken,
  });

  final PushMessagingClient messagingClient;
  final Future<void> Function(String uid, String token) _saveFcmToken;
  final Future<void> Function(String uid) _clearFcmToken;

  String? _activeUid;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<PushNotificationPayload>? _openedAppSub;
  StreamSubscription<PushNotificationPayload>? _foregroundSub;
  bool _initialMessageChecked = false;
  bool _disposed = false;

  /// Requests notification permission, persists the current FCM token to
  /// `/users/{uid}/fcmToken`, and listens to token refreshes for [uid].
  Future<void> syncTokenForUser(String uid) async {
    if (_disposed || uid.trim().isEmpty) {
      return;
    }
    if (_activeUid == uid && _tokenRefreshSub != null) {
      return;
    }

    _activeUid = uid;
    await _tokenRefreshSub?.cancel();
    _tokenRefreshSub = messagingClient.onTokenRefresh.listen(
      (refreshedToken) {
        if (_disposed || _activeUid != uid) {
          return;
        }
        final trimmed = refreshedToken.trim();
        if (trimmed.isNotEmpty) {
          unawaited(_safeSaveToken(uid, trimmed));
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        if (kDebugMode) {
          debugPrint('FCM onTokenRefresh error: $error');
        }
      },
    );

    try {
      await messagingClient.requestPermission();
      final token = await messagingClient.getToken();
      if (_disposed || _activeUid != uid) {
        return;
      }
      if (token != null && token.trim().isNotEmpty) {
        await _safeSaveToken(uid, token.trim());
      }
    } on Object catch (error) {
      if (kDebugMode) {
        debugPrint('FCM token sync skipped: $error');
      }
    }
  }

  /// Stops token refresh listening (e.g., when auth state transitions to null).
  void stopTokenSync() {
    _activeUid = null;
    unawaited(_tokenRefreshSub?.cancel());
    _tokenRefreshSub = null;
  }

  /// Clears `/users/{uid}/fcmToken` to `""` and deletes the local FCM token
  /// **before** `FirebaseAuth.signOut()` so RTDB security rules authorize the
  /// write and signed-out devices never receive push alerts.
  Future<void> clearTokenForUser(String uid) async {
    stopTokenSync();
    if (uid.trim().isEmpty) {
      return;
    }

    try {
      await _clearFcmToken(uid);
    } on Object catch (error) {
      if (kDebugMode) {
        debugPrint('Failed to clear RTDB fcmToken before sign-out: $error');
      }
    }

    try {
      await messagingClient.deleteToken();
    } on Object catch (error) {
      if (kDebugMode) {
        debugPrint('Failed to delete local FCM token on sign-out: $error');
      }
    }
  }

  /// Wires both cold-start (`getInitialMessage`) and background
  /// (`onMessageOpenedApp`) notification taps to [onSelectTab], plus optional
  /// foreground message notifications via [onForegroundMessage].
  Future<void> bindNotificationTaps({
    required void Function(int tabIndex) onSelectTab,
    void Function(PushNotificationPayload payload)? onForegroundMessage,
  }) async {
    if (_disposed) {
      return;
    }

    await _openedAppSub?.cancel();
    _openedAppSub = messagingClient.onMessageOpenedApp.listen(
      (payload) {
        if (_disposed) {
          return;
        }
        final targetTab = tabIndexForPushRoute(payload.data);
        if (targetTab != null) {
          onSelectTab(targetTab);
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        if (kDebugMode) {
          debugPrint('FCM onMessageOpenedApp error: $error');
        }
      },
    );

    await _foregroundSub?.cancel();
    _foregroundSub = messagingClient.onMessage.listen(
      (payload) {
        if (_disposed) {
          return;
        }
        onForegroundMessage?.call(payload);
      },
      onError: (Object error, StackTrace stackTrace) {
        if (kDebugMode) {
          debugPrint('FCM onMessage error: $error');
        }
      },
    );

    if (!_initialMessageChecked) {
      _initialMessageChecked = true;
      try {
        final initialMessage = await messagingClient.getInitialMessage();
        if (!_disposed && initialMessage != null) {
          final targetTab = tabIndexForPushRoute(initialMessage.data);
          if (targetTab != null) {
            onSelectTab(targetTab);
          }
        }
      } on Object catch (error) {
        if (kDebugMode) {
          debugPrint('FCM getInitialMessage error: $error');
        }
      }
    }
  }

  Future<void> _safeSaveToken(String uid, String token) async {
    try {
      await _saveFcmToken(uid, token);
    } on Object catch (error) {
      if (kDebugMode) {
        debugPrint('Failed to persist fcmToken to RTDB: $error');
      }
    }
  }

  void dispose() {
    _disposed = true;
    _activeUid = null;
    unawaited(_tokenRefreshSub?.cancel());
    unawaited(_openedAppSub?.cancel());
    unawaited(_foregroundSub?.cancel());
    _tokenRefreshSub = null;
    _openedAppSub = null;
    _foregroundSub = null;
  }
}
