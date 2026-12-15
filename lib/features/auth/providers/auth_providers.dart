import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/auth_repository.dart';
import '../data/user_profile_repository.dart';

/// Provides the default [FirebaseAuth] instance.
final firebaseAuthProvider = Provider<FirebaseAuth>(
  (ref) => FirebaseAuth.instance,
);

/// Provides the default [FirebaseDatabase] instance.
final firebaseDatabaseProvider = Provider<FirebaseDatabase>(
  (ref) => FirebaseDatabase.instance,
);

/// Provides [AuthRepository] backed by [firebaseAuthProvider].
final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.watch(firebaseAuthProvider)),
);

/// Provides [UserProfileRepository] backed by [firebaseDatabaseProvider].
final userProfileRepositoryProvider = Provider<UserProfileRepository>(
  (ref) => UserProfileRepository(ref.watch(firebaseDatabaseProvider)),
);

/// Streams the signed-in Firebase [User], or `null` when signed out.
final authStateProvider = StreamProvider<User?>((ref) {
  return ref.watch(authRepositoryProvider).authStateChanges();
});

/// Streams `/users/{uid}/boundDeviceId` for the currently signed-in user.
///
/// Emits `null` when signed out or when no feeder has been linked yet.
final boundDeviceIdProvider = StreamProvider<String?>((ref) {
  final uid = ref.watch(
    authStateProvider.select((asyncUser) => asyncUser.asData?.value?.uid),
  );
  if (uid == null) {
    return Stream<String?>.value(null);
  }
  return ref.watch(userProfileRepositoryProvider).watchBoundDeviceId(uid);
});
