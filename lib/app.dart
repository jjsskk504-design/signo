import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'state/providers.dart';
import 'state/tts.dart';
import 'state/web_audio_stub.dart' if (dart.library.js_interop) 'state/web_audio_web.dart';
import 'ui/screens/brand_splash.dart';
import 'ui/screens/celebration_screen.dart';
import 'ui/screens/home_screen.dart';
import 'ui/screens/onboarding_screen.dart';
import 'l10n/strings.dart';
import 'ui/theme.dart';

class SignSwipeApp extends ConsumerWidget {
  const SignSwipeApp({super.key});

  static final navigatorKey = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Load the recorded pronunciations now, so the first tap can play one.
    ref.watch(pronouncerProvider);
    final onboarded = ref.watch(settingsProvider.select((s) => s.onboarded));
    final lang = ref.watch(settingsProvider.select((s) => s.uiLanguage));
    final theme = ref.watch(settingsProvider.select((s) => s.theme));
    return MaterialApp(
      title: 'Signo',
      navigatorKey: navigatorKey,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(lang),
      darkTheme: AppTheme.dark(lang),
      themeMode: switch (theme) {
        'light' => ThemeMode.light,
        'system' => ThemeMode.system,
        _ => ThemeMode.dark,
      },
      locale: localeFor(lang),
      supportedLocales: [for (final l in appLanguages) localeFor(l)],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: onboarded ? const HomeScreen() : const OnboardingScreen(),
      // Web: the first touch unlocks sound on phone browsers.
      // Status bar icons that suit the theme on every screen that doesn't set
      // its own (the dark study and camera screens do), so they don't stay
      // white after leaving those.
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: Theme.of(context).brightness == Brightness.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        child: Listener(
          onPointerDown: (_) => webUnlockAudio(),
          child: CelebrationListener(navigatorKey: navigatorKey, child: BrandSplashGate(child: child!)),
        ),
      ),
    );
  }
}
