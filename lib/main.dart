import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final options = DefaultFirebaseOptions.currentPlatform;
  final isPlaceholderConfig = options.apiKey.startsWith('REPLACE_WITH_');

  if (!isPlaceholderConfig) {
    await Firebase.initializeApp(options: options);
  } else if (kDebugMode) {
    debugPrint(
      'Firebase not initialized: run `flutterfire configure --platforms=android` '
      'to generate lib/firebase_options.dart (see docs/firebase-setup.md).',
    );
  }

  runApp(const ProviderScope(child: PeederApp()));
}
