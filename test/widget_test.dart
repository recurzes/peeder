import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peeder/app.dart';
import 'package:peeder/core/theme/app_colors.dart';

void main() {
  testWidgets('PeederApp renders theme preview with semantic status colors', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: PeederApp()));

    expect(find.text('Peeder'), findsOneWidget);
    expect(find.text('Design System Preview'), findsOneWidget);
    expect(find.text('Synced to Feeder'), findsOneWidget);
    expect(find.text('Water OK'), findsOneWidget);
    expect(find.text('Low Food (< 15%)'), findsOneWidget);
    expect(find.text('Water FAULT'), findsOneWidget);

    final BuildContext context = tester.element(find.text('Peeder'));
    expect(context.statusColors.ok, AppColors.ok);
    expect(context.statusColors.warning, AppColors.warning);
    expect(context.statusColors.fault, AppColors.fault);
  });
}
