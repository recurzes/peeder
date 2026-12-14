// Placeholder generated structure for FlutterFire CLI.
// Replace this file by running:
//   flutterfire configure --platforms=android --android-package-name=com.peeder.app
//
// IMPORTANT: Ensure the generated Android FirebaseOptions includes your
// regional Realtime Database `databaseURL` (e.g., asia-southeast1).
// See `docs/firebase-setup.md` for full setup steps.

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError(
        'DefaultFirebaseOptions are not configured for web (Peeder V1 is Android-only).',
      );
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are only configured for Android in Peeder V1.',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'REPLACE_WITH_ANDROID_API_KEY',
    appId: 'REPLACE_WITH_ANDROID_APP_ID',
    messagingSenderId: 'REPLACE_WITH_MESSAGING_SENDER_ID',
    projectId: 'REPLACE_WITH_FIREBASE_PROJECT_ID',
    databaseURL: 'REPLACE_WITH_REGIONAL_RTDB_URL',
    storageBucket: 'REPLACE_WITH_STORAGE_BUCKET',
  );
}
