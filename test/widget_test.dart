import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:peeder/app.dart';
import 'package:peeder/core/theme/app_colors.dart';
import 'package:peeder/features/auth/providers/auth_providers.dart';

void main() {
  testWidgets(
    'PeederApp applies semantic status colors and shows SignInScreen when signed out',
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

      expect(find.text('Sign in to Peeder'), findsOneWidget);
      expect(find.text('Sign In'), findsOneWidget);

      final BuildContext context = tester.element(
        find.text('Sign in to Peeder'),
      );
      expect(context.statusColors.ok, AppColors.ok);
      expect(context.statusColors.warning, AppColors.warning);
      expect(context.statusColors.fault, AppColors.fault);
    },
  );
}
