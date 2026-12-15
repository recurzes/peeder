import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:peeder/app.dart';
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

class _FakeUserCredential implements UserCredential {
  _FakeUserCredential(this.user);

  @override
  final User? user;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository({User? initialUser}) : _currentUser = initialUser;

  final StreamController<User?> _authController =
      StreamController<User?>.broadcast();

  User? _currentUser;
  int signInCalls = 0;
  int signUpCalls = 0;
  int signOutCalls = 0;
  int passwordResetCalls = 0;
  String? lastSignInEmail;
  String? lastSignInPassword;
  String? lastResetEmail;

  Future<UserCredential> Function(String email, String password)? onSignIn;
  Future<UserCredential> Function(String email, String password)? onSignUp;

  @override
  User? get currentUser => _currentUser;

  @override
  Stream<User?> authStateChanges() async* {
    yield _currentUser;
    yield* _authController.stream;
  }

  void emitUser(User? user) {
    _currentUser = user;
    _authController.add(user);
  }

  @override
  Future<UserCredential> signIn(String email, String password) async {
    signInCalls++;
    lastSignInEmail = email;
    lastSignInPassword = password;
    if (onSignIn != null) {
      return onSignIn!(email, password);
    }
    final user = _FakeUser(uid: 'owner-uid-001', email: email);
    emitUser(user);
    return _FakeUserCredential(user);
  }

  @override
  Future<UserCredential> signUp(String email, String password) async {
    signUpCalls++;
    if (onSignUp != null) {
      return onSignUp!(email, password);
    }
    final user = _FakeUser(uid: 'new-owner-uid', email: email);
    emitUser(user);
    return _FakeUserCredential(user);
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    passwordResetCalls++;
    lastResetEmail = email;
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    emitUser(null);
  }

  void dispose() {
    unawaited(_authController.close());
  }
}

class _FakeUserProfileRepository implements UserProfileRepository {
  final Map<String, String> savedEmails = <String, String>{};
  final Map<String, String> savedFcmTokens = <String, String>{};
  final StreamController<String?> boundDeviceController =
      StreamController<String?>.broadcast();
  String? initialBoundDeviceId;
  bool hasInitialValue = true;
  int watchCalls = 0;

  @override
  Future<void> saveUserEmail(String uid, String email) async {
    savedEmails[uid] = email;
  }

  @override
  Future<void> saveFcmToken(String uid, String token) async {
    savedFcmTokens[uid] = token;
  }

  @override
  Future<void> clearFcmToken(String uid) async {
    savedFcmTokens[uid] = '';
  }

  @override
  Stream<String?> watchBoundDeviceId(String uid) async* {
    watchCalls++;
    if (hasInitialValue) {
      yield initialBoundDeviceId;
    }
    yield* boundDeviceController.stream;
  }

  void dispose() {
    unawaited(boundDeviceController.close());
  }
}

void main() {
  group('Phase 2 Sign-in, Device Binding & AppShell (Figma baseline)', () {
    testWidgets(
      'SignInScreen validates fields, handles forgot password, maps auth errors, and prevents double submits',
      (WidgetTester tester) async {
        final fakeAuth = _FakeAuthRepository();
        final fakeProfiles = _FakeUserProfileRepository();
        addTearDown(() {
          fakeAuth.dispose();
          fakeProfiles.dispose();
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authRepositoryProvider.overrideWithValue(fakeAuth),
              userProfileRepositoryProvider.overrideWithValue(fakeProfiles),
              telemetryProvider.overrideWith(
                (ref) => Stream<Telemetry?>.value(
                  Telemetry(
                    isOnline: true,
                    lastSeenAt: DateTime.now().millisecondsSinceEpoch,
                    foodLevelPct: 82,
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
            child: const PeederApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Welcome back!'), findsOneWidget);

        // Empty submission triggers validation without calling signIn.
        await tester.tap(find.text('Sign in'));
        await tester.pump();
        expect(find.text('Please enter your email address.'), findsOneWidget);
        expect(find.text('Please enter your password.'), findsOneWidget);
        expect(fakeAuth.signInCalls, 0);

        // Forgot password with valid email calls sendPasswordResetEmail.
        final emailField = find.byType(TextFormField).at(0);
        final passwordField = find.byType(TextFormField).at(1);
        await tester.enterText(emailField, 'owner@peeder.test');
        await tester.tap(find.text('Forgot password?'));
        await tester.pumpAndSettle();
        expect(fakeAuth.passwordResetCalls, 1);
        expect(fakeAuth.lastResetEmail, 'owner@peeder.test');
        expect(
          find.text('Password reset link sent to owner@peeder.test'),
          findsOneWidget,
        );
        ScaffoldMessenger.of(
          tester.element(find.text('Welcome back!')),
        ).clearSnackBars();
        await tester.pumpAndSettle();

        // Wrong password displays readable FirebaseAuthException message.
        fakeAuth.onSignIn = (email, password) async {
          throw FirebaseAuthException(code: 'wrong-password');
        };
        await tester.enterText(passwordField, 'wrongpass');
        await tester.tap(find.text('Sign in'));
        await tester.pumpAndSettle();
        expect(
          find.text('Incorrect password. Please try again.'),
          findsOneWidget,
        );

        // In-flight sign-in disables button and shows spinner.
        final completer = Completer<UserCredential>();
        fakeAuth.onSignIn = (email, password) => completer.future;
        await tester.tap(find.text('Sign in'));
        await tester.pump();
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        final FilledButton submitButton = tester.widget<FilledButton>(
          find.byType(FilledButton),
        );
        expect(submitButton.onPressed, isNull);

        final user = _FakeUser(uid: 'owner-uid-001', email: 'owner@peeder.test');
        fakeProfiles.initialBoundDeviceId = 'feeder-001';
        fakeAuth.emitUser(user);
        completer.complete(_FakeUserCredential(user));
        await tester.pumpAndSettle();

        expect(find.text('Food in hopper'), findsOneWidget);
        expect(find.text('feeder-001'), findsOneWidget);
      },
    );

    testWidgets(
      'SignUpScreen validates confirm password, writes /users/{uid}/email, and routes to unlinked screen',
      (WidgetTester tester) async {
        final fakeAuth = _FakeAuthRepository();
        final fakeProfiles = _FakeUserProfileRepository()
          ..initialBoundDeviceId = null;
        addTearDown(() {
          fakeAuth.dispose();
          fakeProfiles.dispose();
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authRepositoryProvider.overrideWithValue(fakeAuth),
              userProfileRepositoryProvider.overrideWithValue(fakeProfiles),
              telemetryProvider.overrideWith(
                (ref) => Stream<Telemetry?>.value(
                  Telemetry(
                    isOnline: true,
                    lastSeenAt: DateTime.now().millisecondsSinceEpoch,
                    foodLevelPct: 82,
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
            child: const PeederApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Navigate to Sign-Up screen.
        await tester.tap(find.text('Create an account'));
        await tester.pumpAndSettle();
        expect(find.text('Create your account'), findsOneWidget);

        // Mismatched confirm password triggers Figma validation error.
        final emailField = find.byType(TextFormField).at(0);
        final passwordField = find.byType(TextFormField).at(1);
        final confirmField = find.byType(TextFormField).at(2);

        await tester.enterText(emailField, 'newowner@peeder.test');
        await tester.enterText(passwordField, 'secret123');
        await tester.enterText(confirmField, 'different123');
        await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
        await tester.pump();
        expect(find.text("Passwords don't match"), findsOneWidget);
        expect(fakeAuth.signUpCalls, 0);

        // Matching passwords create account and save email to RTDB.
        await tester.enterText(confirmField, 'secret123');
        await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
        await tester.pumpAndSettle();

        expect(fakeAuth.signUpCalls, 1);
        expect(
          fakeProfiles.savedEmails['new-owner-uid'],
          'newowner@peeder.test',
        );
        expect(find.text('No feeder linked yet'), findsOneWidget);
        expect(find.text('new-owner-uid'), findsOneWidget);
      },
    );

    testWidgets(
      'UnlinkedDeviceScreen copies UID, supports Check again, and transitions live to AppShell',
      (WidgetTester tester) async {
        String? copiedText;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (MethodCall call) async {
            if (call.method == 'Clipboard.setData') {
              final args = call.arguments as Map<dynamic, dynamic>;
              copiedText = args['text'] as String?;
            }
            return null;
          },
        );
        addTearDown(() {
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          );
        });

        final user = _FakeUser(uid: 'uid-unlinked-42', email: 'pet@peeder.test');
        final fakeAuth = _FakeAuthRepository(initialUser: user);
        final fakeProfiles = _FakeUserProfileRepository()
          ..initialBoundDeviceId = null;
        addTearDown(() {
          fakeAuth.dispose();
          fakeProfiles.dispose();
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authRepositoryProvider.overrideWithValue(fakeAuth),
              userProfileRepositoryProvider.overrideWithValue(fakeProfiles),
              telemetryProvider.overrideWith(
                (ref) => Stream<Telemetry?>.value(
                  Telemetry(
                    isOnline: true,
                    lastSeenAt: DateTime.now().millisecondsSinceEpoch,
                    foodLevelPct: 82,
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
            child: const PeederApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('No feeder linked yet'), findsOneWidget);
        expect(find.text('YOUR USER ID'), findsOneWidget);
        expect(find.text('uid-unlinked-42'), findsOneWidget);

        // Copy UID action copies to clipboard and displays snackbar.
        await tester.tap(find.text('Copy'));
        await tester.pump();
        expect(copiedText, 'uid-unlinked-42');
        expect(find.text('User ID copied to clipboard'), findsOneWidget);

        // Check again refreshes boundDeviceIdProvider.
        final initialWatchCalls = fakeProfiles.watchCalls;
        await tester.tap(find.text('Check again'));
        await tester.pumpAndSettle();
        expect(fakeProfiles.watchCalls, greaterThan(initialWatchCalls));

        // Admin provisions boundDeviceId in RTDB -> live transition to AppShell.
        fakeProfiles.boundDeviceController.add('feeder-001');
        await tester.pumpAndSettle();

        expect(find.text('Food in hopper'), findsOneWidget);
        expect(find.text('feeder-001'), findsOneWidget);
      },
    );

    testWidgets(
      'AppShell switches between Home, Schedule, and History tabs and signs out to SignInScreen',
      (WidgetTester tester) async {
        final user = _FakeUser(uid: 'owner-uid-001', email: 'owner@peeder.test');
        final fakeAuth = _FakeAuthRepository(initialUser: user);
        final fakeProfiles = _FakeUserProfileRepository()
          ..initialBoundDeviceId = 'feeder-001';
        addTearDown(() {
          fakeAuth.dispose();
          fakeProfiles.dispose();
        });

        final container = ProviderContainer(
          overrides: [
            authRepositoryProvider.overrideWithValue(fakeAuth),
            userProfileRepositoryProvider.overrideWithValue(fakeProfiles),
            telemetryProvider.overrideWith(
              (ref) => Stream<Telemetry?>.value(
                Telemetry(
                  isOnline: true,
                  lastSeenAt: DateTime.now().millisecondsSinceEpoch,
                  foodLevelPct: 82,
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

        // Starts on Home tab.
        expect(container.read(selectedTabProvider), AppTabIndex.home);
        expect(find.text('Food in hopper'), findsOneWidget);

        // Switch to Schedule tab.
        await tester.tap(find.text('Schedule'));
        await tester.pumpAndSettle();
        expect(container.read(selectedTabProvider), AppTabIndex.schedule);
        expect(find.text('Feeding times'), findsOneWidget);

        // Switch to History tab.
        await tester.tap(find.text('History'));
        await tester.pumpAndSettle();
        expect(container.read(selectedTabProvider), AppTabIndex.history);
        expect(find.text('No activity recorded yet'), findsOneWidget);

        // Programmatic tab switch (used by Phase 7 notification taps).
        container.read(selectedTabProvider.notifier).setTab(AppTabIndex.home);
        await tester.pumpAndSettle();
        expect(find.text('Food in hopper'), findsOneWidget);

        // Sign out returns cleanly to SignInScreen.
        await tester.tap(find.byTooltip('Sign out'));
        await tester.pumpAndSettle();
        expect(fakeAuth.signOutCalls, 1);
        expect(find.text('Welcome back!'), findsOneWidget);
      },
    );
  });
}
