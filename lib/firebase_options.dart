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
    apiKey: 'AIzaSyD7Lt3aq-JwoboKcxiusYF_D3ROaELDeoc',
    appId: '1:107832450779:android:85d453a8a72a0af578f6fe',
    messagingSenderId: '107832450779',
    projectId: 'peeder-4c20e',
    databaseURL:
        'https://peeder-4c20e-default-rtdb.asia-southeast1.firebasedatabase.app',
    storageBucket: 'peeder-4c20e.firebasestorage.app',
  );
}
