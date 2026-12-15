import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/providers/auth_providers.dart';
import '../widgets/app_shell.dart';
import 'fcm_service.dart';

/// Provides [PushMessagingClient], falling back safely to
/// [NoopPushMessagingClient] when Firebase has not been initialized.
final pushMessagingClientProvider = Provider<PushMessagingClient>((ref) {
  if (Firebase.apps.isEmpty) {
    return const NoopPushMessagingClient();
  }
  return FirebaseMessagingClient(FirebaseMessaging.instance);
});

/// Provides the app-scoped [FcmService] handling token sync, tap routing, and
/// pre-sign-out cleanup.
///
/// Resolves [userProfileRepositoryProvider] lazily so binding notification tap
/// handlers before sign-in (or in placeholder/test runs without Firebase init)
/// never triggers `FirebaseDatabase.instance` prematurely.
final fcmServiceProvider = Provider<FcmService>((ref) {
  final service = FcmService(
    messagingClient: ref.watch(pushMessagingClientProvider),
    saveFcmToken: (uid, token) =>
        ref.read(userProfileRepositoryProvider).saveFcmToken(uid, token),
    clearFcmToken: (uid) =>
        ref.read(userProfileRepositoryProvider).clearFcmToken(uid),
  );
  ref.onDispose(service.dispose);
  return service;
});

/// Signs the current user out while clearing `/users/{uid}/fcmToken` **before**
/// revoking Firebase Auth so RTDB security rules permit the cleanup write.
Future<void> signOutWithFcmCleanup(WidgetRef ref) async {
  final currentUid = ref.read(authRepositoryProvider).currentUser?.uid;
  if (currentUid != null && currentUid.isNotEmpty) {
    await ref.read(fcmServiceProvider).clearTokenForUser(currentUid);
  }
  await ref.read(authRepositoryProvider).signOut();
  ref.read(selectedTabProvider.notifier).setTab(AppTabIndex.home);
}
