import 'package:flutter_test/flutter_test.dart';
import 'package:peeder/features/auth/presentation/auth_validators.dart';

void main() {
  group('AuthValidators', () {
    test('validates email addresses', () {
      expect(AuthValidators.email(null), isNotNull);
      expect(AuthValidators.email('   '), isNotNull);
      expect(AuthValidators.email('not-an-email'), isNotNull);
      expect(AuthValidators.email('owner@'), isNotNull);
      expect(AuthValidators.email('owner@peeder.test'), isNull);
      expect(AuthValidators.email('  owner@peeder.test  '), isNull);
    });

    test('validates sign-in password', () {
      expect(AuthValidators.signInPassword(null), isNotNull);
      expect(AuthValidators.signInPassword(''), isNotNull);
      expect(AuthValidators.signInPassword('1234'), isNull);
    });

    test('validates sign-up password length', () {
      expect(AuthValidators.signUpPassword(null), isNotNull);
      expect(AuthValidators.signUpPassword(''), isNotNull);
      expect(AuthValidators.signUpPassword('12345'), isNotNull);
      expect(AuthValidators.signUpPassword('123456'), isNull);
    });

    test('validates confirm password matches password', () {
      expect(AuthValidators.confirmPassword('', 'secret1'), isNotNull);
      expect(AuthValidators.confirmPassword('secret2', 'secret1'), isNotNull);
      expect(AuthValidators.confirmPassword('secret1', 'secret1'), isNull);
    });
  });
}
