import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peeder/features/auth/data/auth_error_mapper.dart';

void main() {
  group('AuthErrorMapper', () {
    test('maps common FirebaseAuthException codes to readable messages', () {
      expect(
        AuthErrorMapper.map(FirebaseAuthException(code: 'invalid-credential')),
        'Incorrect email or password. Please try again.',
      );
      expect(
        AuthErrorMapper.map(FirebaseAuthException(code: 'wrong-password')),
        'Incorrect password. Please try again.',
      );
      expect(
        AuthErrorMapper.map(FirebaseAuthException(code: 'user-not-found')),
        'No account found with that email address.',
      );
      expect(
        AuthErrorMapper.map(FirebaseAuthException(code: 'invalid-email')),
        'Please enter a valid email address.',
      );
      expect(
        AuthErrorMapper.map(
          FirebaseAuthException(code: 'email-already-in-use'),
        ),
        'An account already exists with this email.',
      );
      expect(
        AuthErrorMapper.map(FirebaseAuthException(code: 'weak-password')),
        contains('at least 6 characters'),
      );
      expect(
        AuthErrorMapper.map(FirebaseAuthException(code: 'too-many-requests')),
        contains('Too many attempts'),
      );
      expect(
        AuthErrorMapper.map(
          FirebaseAuthException(code: 'network-request-failed'),
        ),
        contains('Network error'),
      );
      expect(
        AuthErrorMapper.map(FirebaseAuthException(code: 'some-unknown-code')),
        'Authentication failed. Please try again.',
      );
    });

    test('maps FirebaseException codes for RTDB and setup errors', () {
      expect(
        AuthErrorMapper.map(
          FirebaseException(plugin: 'firebase_database', code: 'permission-denied'),
        ),
        contains('Permission denied'),
      );
      expect(
        AuthErrorMapper.map(
          FirebaseException(plugin: 'firebase_database', code: 'unavailable'),
        ),
        contains('Network error'),
      );
      expect(
        AuthErrorMapper.map(
          FirebaseException(plugin: 'firebase_core', code: 'no-app'),
        ),
        contains('Firebase is not configured'),
      );
    });

    test('maps generic exceptions safely without leaking details', () {
      expect(
        AuthErrorMapper.map(StateError('internal stack trace')),
        'Something went wrong. Please try again.',
      );
    });
  });
}
