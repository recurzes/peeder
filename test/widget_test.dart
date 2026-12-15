import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:peeder/app.dart';
import 'package:peeder/core/theme/app_colors.dart';
import 'package:peeder/core/theme/app_theme.dart';
import 'package:peeder/features/auth/providers/auth_providers.dart';

void main() {
  testWidgets(
    'PeederApp applies Figma Light & Dark tokens and shows SignInScreen when signed out',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authStateProvider.overrideWith((ref) => Stream<User?>.value(null)),
          ],
          child: const PeederApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Welcome back!'), findsOneWidget);
      expect(find.text('Sign in'), findsOneWidget);

      final BuildContext context = tester.element(find.text('Welcome back!'));
      expect(Theme.of(context).colorScheme.primary, AppColors.primaryLight);
      expect(Theme.of(context).scaffoldBackgroundColor, AppColors.bgLight);
      expect(context.statusColors.ok, AppColors.okLight);
      expect(context.statusColors.warning, AppColors.warningLight);
      expect(context.statusColors.fault, AppColors.faultLight);
      expect(context.statusColors.water, AppColors.waterLight);

      final darkTheme = AppTheme.dark();
      final darkStatus = darkTheme.extension<AppStatusColors>()!;
      expect(darkTheme.scaffoldBackgroundColor, AppColors.bgDark);
      expect(darkTheme.colorScheme.primary, AppColors.primaryDarkMode);
      expect(darkStatus.ok, AppColors.okDark);
      expect(darkStatus.water, AppColors.waterDark);
    },
  );
}
