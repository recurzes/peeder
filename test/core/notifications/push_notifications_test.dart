import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peeder/app.dart';
import 'package:peeder/core/notifications/fcm_providers.dart';
import 'package:peeder/core/notifications/fcm_service.dart';
import 'package:peeder/core/widgets/app_shell.dart';
import 'package:peeder/features/auth/data/auth_repository.dart';
import 'package:peeder/features/auth/data/user_profile_repository.dart';
import 'package:peeder/features/auth/providers/auth_providers.dart';
import 'package:peeder/features/dashboard/domain/telemetry.dart';
import 'package:peeder/features/dashboard/providers/telemetry_providers.dart';
import 'package:peeder/features/history/domain/activity_log.dart';
import 'package:peeder/features/history/providers/history_providers.dart';
import 'package:peeder/features/schedule/domain/feeder_config.dart';
import 'package:peeder/features/schedule/domain/reported_state.dart';
import 'package:peeder/features/schedule/providers/config_providers.dart';

class _FakeUser implements User {
  _FakeUser({required this.uid, this.email});

  @override
  final String uid;

  @override
  final String? email;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePushMessagingClient implements PushMessagingClient {
  _FakePushMessagingClient({
    this.initialToken = 'fcm-token-initial',
    this.initialMessage,
    this.eventLog,
  });

  final String? initialToken;
  final PushNotificationPayload? initialMessage;
  final List<String>? eventLog;

  int requestPermissionCalls = 0;
  int getTokenCalls = 0;
  int deleteTokenCalls = 0;

  final StreamController<String> tokenRefreshController =
      StreamController<String>.broadcast();
  final StreamController<PushNotificationPayload> openedAppController =
      StreamController<PushNotificationPayload>.broadcast();
  final StreamController<PushNotificationPayload> foregroundController =
      StreamController<PushNotificationPayload>.broadcast();

  @override
  Future<void> requestPermission() async {
    requestPermissionCalls++;
    eventLog?.add('requestPermission');
  }

  @override
  Future<String?> getToken() async {
    getTokenCalls++;
    eventLog?.add('getToken');
    return initialToken;
  }

  @override
  Future<void> deleteToken() async {
    deleteTokenCalls++;
    eventLog?.add('deleteToken');
  }

  @override
  Stream<String> get onTokenRefresh => tokenRefreshController.stream;

  @override
  Future<PushNotificationPayload?> getInitialMessage() async => initialMessage;

  @override
  Stream<PushNotificationPayload> get onMessageOpenedApp =>
      openedAppController.stream;

  @override
  Stream<PushNotificationPayload> get onMessage => foregroundController.stream;

  void dispose() {
    unawaited(tokenRefreshController.close());
    unawaited(openedAppController.close());
    unawaited(foregroundController.close());
  }
}

class _FakeAuthRepo implements AuthRepository {
  _FakeAuthRepo({User? initialUser, this.eventLog}) : _current = initialUser;

  final List<String>? eventLog;
  final StreamController<User?> _controller =
      StreamController<User?>.broadcast();
  User? _current;

  @override
  User? get currentUser => _current;

  @override
  Stream<User?> authStateChanges() async* {
    yield _current;
    yield* _controller.stream;
  }

  @override
  Future<void> signOut() async {
    eventLog?.add('signOut');
    _current = null;
    _controller.add(null);
  }

  @override
  Future<UserCredential> signIn(String email, String password) =>
      throw UnimplementedError();

  @override
  Future<UserCredential> signUp(String email, String password) =>
      throw UnimplementedError();

  @override
  Future<void> sendPasswordResetEmail(String email) =>
      throw UnimplementedError();

  void dispose() {
    unawaited(_controller.close());
  }
}

class _FakeProfileRepo implements UserProfileRepository {
  _FakeProfileRepo({this.eventLog});

  final List<String>? eventLog;
  final Map<String, String> fcmTokens = <String, String>{};

  @override
  Future<void> saveUserEmail(String uid, String email) async {}

  @override
  Future<void> saveFcmToken(String uid, String token) async {
    eventLog?.add('saveFcmToken:$token');
    fcmTokens[uid] = token;
  }

  @override
  Future<void> clearFcmToken(String uid) async {
    eventLog?.add('clearFcmToken:$uid');
    fcmTokens[uid] = '';
  }

  @override
  Stream<String?> watchBoundDeviceId(String uid) =>
      Stream<String?>.value('feeder-001');
}

void main() {
  group('tabIndexForPushRoute', () {
    test('maps canonical routes and ignores unknown values safely', () {
      expect(tabIndexForPushRoute(const {'route': 'home'}), AppTabIndex.home);
      expect(
        tabIndexForPushRoute(const {'route': 'HISTORY'}),
        AppTabIndex.history,
      );
      expect(
        tabIndexForPushRoute(const {'route': ' schedule '}),
        AppTabIndex.schedule,
      );
      expect(tabIndexForPushRoute(const {'route': 'unknown'}), isNull);
      expect(tabIndexForPushRoute(const <String, dynamic>{}), isNull);
    });
  });

  group('Phase 7 FCM token lifecycle, tap routing & sign-out cleanup', () {
    testWidgets(
      'syncs FCM token on auth, updates on refresh, routes cold-start/background taps, shows foreground alerts, and clears token before signOut',
      (WidgetTester tester) async {
        final eventLog = <String>[];
        final user = _FakeUser(uid: 'owner-uid-7', email: 'owner@peeder.test');
        final fakeAuth = _FakeAuthRepo(initialUser: user, eventLog: eventLog);
        final fakeProfiles = _FakeProfileRepo(eventLog: eventLog);
        final fakeMessaging = _FakePushMessagingClient(
          initialToken: 'tok-v1',
          initialMessage: const PushNotificationPayload(
            title: 'Water Refill Fault',
            body: 'Check reservoir',
            data: <String, dynamic>{
              'route': 'history',
              'alertType': 'WATER_FAULT',
              'deviceId': 'feeder-001',
            },
          ),
          eventLog: eventLog,
        );
        addTearDown(() {
          fakeAuth.dispose();
          fakeMessaging.dispose();
        });

        final container = ProviderContainer(
          overrides: [
            authRepositoryProvider.overrideWithValue(fakeAuth),
            userProfileRepositoryProvider.overrideWithValue(fakeProfiles),
            pushMessagingClientProvider.overrideWithValue(fakeMessaging),
            telemetryProvider.overrideWith(
              (ref) => Stream<Telemetry?>.value(
                Telemetry(
                  isOnline: true,
                  lastSeenAt: DateTime.now().millisecondsSinceEpoch,
                  foodLevelPct: 80,
                  waterState: WaterState.ok,
                ),
              ),
            ),
            serverTimeOffsetProvider.overrideWith((ref) => Stream<int>.value(0)),
            desiredConfigProvider.overrideWith(
              (ref) => Stream<FeederConfig>.value(FeederConfig.defaults()),
            ),
            reportedStateProvider.overrideWith(
              (ref) => Stream<ReportedState?>.value(null),
            ),
            activityLogsProvider.overrideWith(
              (ref) => Stream<List<ActivityLog>>.value(const <ActivityLog>[]),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const PeederApp(),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Permission requested & initial FCM token saved to /users/{uid}/fcmToken.
        expect(fakeMessaging.requestPermissionCalls, 1);
        expect(fakeProfiles.fcmTokens['owner-uid-7'], 'tok-v1');

        // 2. Cold-start tap (getInitialMessage with route=history) opened History tab.
        expect(container.read(selectedTabProvider), AppTabIndex.history);

        // 3. Token refresh updates /users/{uid}/fcmToken live.
        fakeMessaging.tokenRefreshController.add('tok-v2');
        await tester.pumpAndSettle();
        expect(fakeProfiles.fcmTokens['owner-uid-7'], 'tok-v2');

        // 4. Background tap (onMessageOpenedApp with route=home) switches to Home.
        fakeMessaging.openedAppController.add(
          const PushNotificationPayload(
            title: 'Feeder Tipped Over!',
            body: 'Tilt sensor triggered.',
            data: <String, dynamic>{
              'route': 'home',
              'alertType': 'TILT',
              'deviceId': 'feeder-001',
            },
          ),
        );
        await tester.pumpAndSettle();
        expect(container.read(selectedTabProvider), AppTabIndex.home);

        // 5. Foreground notification shows a concise SnackBar cleanly.
        fakeMessaging.foregroundController.add(
          const PushNotificationPayload(
            title: 'Low Food Alert',
            body: 'Hopper at 12%',
            data: <String, dynamic>{'route': 'home'},
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Low Food Alert — Hopper at 12%'), findsOneWidget);

        // 6. Sign-out clears RTDB fcmToken & deletes local token STRICTLY BEFORE signOut().
        eventLog.clear();
        await tester.tap(find.byTooltip('Sign out'));
        await tester.pumpAndSettle();

        expect(fakeProfiles.fcmTokens['owner-uid-7'], '');
        expect(fakeMessaging.deleteTokenCalls, 1);
        expect(eventLog, <String>[
          'clearFcmToken:owner-uid-7',
          'deleteToken',
          'signOut',
        ]);
        expect(find.text('Welcome back!'), findsOneWidget);
      },
    );
  });
}
