import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/app_theme.dart';
import 'core/widgets/theme_preview_screen.dart';

/// Root widget for the Peeder Android application.
class PeederApp extends ConsumerWidget {
  const PeederApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: 'Peeder',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: const ThemePreviewScreen(),
    );
  }
}
