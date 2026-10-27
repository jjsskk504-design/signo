import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'state/providers.dart';
import 'ui/cjk_fonts.dart';
import 'ui/widgets/photo_image.dart' show initLocalFiles;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  await initLocalFiles();
  // Web: Japanese and Chinese glyphs from the app's own files (not the
  // network); the first frame needn't wait for them.
  loadCjkFonts().catchError((Object e) => debugPrint('CJK fonts: $e'));
  runApp(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: const SignSwipeApp(),
    ),
  );
}
