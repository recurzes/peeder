import 'package:firebase_auth/firebase_auth.dart';

/// Maps Firebase Authentication and Realtime Database exceptions into concise,
/// human-readable error messages safe to display in the UI.
abstract final class AuthErrorMapper {
  static String map(Object error) {
    if (error is FirebaseAuthException) {
      return _mapAuthCode(error.code);
    }
    if (error is FirebaseException) {
      return _mapFirebaseCode(error.code);
    }
    return 'Something went wrong. Please try again.';
  }

  static String _mapAuthCode(String code) {
    return switch (code) {
      'invalid-credential' => 'Incorrect email or password. Please try again.',
      'wrong-password' => 'Incorrect password. Please try again.',
      'user-not-found' => 'No account found with that email address.',
      'invalid-email' => 'Please enter a valid email address.',
      'user-disabled' => 'This account has been disabled.',
      'email-already-in-use' => 'An account already exists with this email.',
      'weak-password' =>
        'Password is too weak. Choose a stronger password (at least 6 characters).',
      'operation-not-allowed' =>
        'Email/password sign-in is not enabled for this app.',
      'too-many-requests' =>
        'Too many attempts. Please wait a moment and try again.',
      'network-request-failed' =>
        'Network error. Check your internet connection and try again.',
      'channel-error' => 'Please enter both your email and password.',
      _ => 'Authentication failed. Please try again.',
    };
  }

  static String _mapFirebaseCode(String code) {
    return switch (code) {
      'permission-denied' =>
        'Permission denied while accessing your account data.',
      'network-error' ||
      'disconnected' ||
      'unavailable' =>
        'Network error. Check your internet connection and try again.',
      'no-app' =>
        'Firebase is not configured yet. See docs/firebase-setup.md.',
      _ => 'A server error occurred. Please try again.',
    };
  }
}
