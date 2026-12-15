import 'package:firebase_database/firebase_database.dart';

import '../../../core/constants/rtdb_paths.dart';

/// Handles owner-scoped `/users/{uid}` RTDB profile writes and streams.
///
/// Security boundary: `/users/{uid}/boundDeviceId` is strictly read-only to
/// mobile clients per `database.rules.json`. Profile initialization writes
/// **only** `/users/{uid}/email` so `boundDeviceId` is never touched.
class UserProfileRepository {
  UserProfileRepository(this._database);

  final FirebaseDatabase _database;

  /// Persists the owner's email at `/users/{uid}/email` without touching
  /// `/users/{uid}/boundDeviceId`.
  Future<void> saveUserEmail(String uid, String email) {
    final normalizedEmail = email.trim();
    return _database.ref(RtdbPaths.userEmail(uid)).set(normalizedEmail);
  }

  /// Persists the device's FCM registration token at `/users/{uid}/fcmToken`
  /// without touching `/users/{uid}/boundDeviceId`.
  Future<void> saveFcmToken(String uid, String token) {
    return _database.ref(RtdbPaths.userFcmToken(uid)).set(token.trim());
  }

  /// Clears `/users/{uid}/fcmToken` to `""` before sign-out so signed-out
  /// devices never receive push alerts (matches `database.rules.json`
  /// `newData.isString()` and `docs/rtdb-contract.md`).
  Future<void> clearFcmToken(String uid) {
    return _database.ref(RtdbPaths.userFcmToken(uid)).set('');
  }

  /// Streams `/users/{uid}/boundDeviceId` in real time.
  ///
  /// Emits `null` when no feeder is linked or when the stored value is empty.
  Stream<String?> watchBoundDeviceId(String uid) {
    return _database.ref(RtdbPaths.userBoundDeviceId(uid)).onValue.map((event) {
      final value = event.snapshot.value;
      if (value is String) {
        final trimmed = value.trim();
        if (trimmed.isNotEmpty) {
          return trimmed;
        }
      }
      return null;
    });
  }
}
