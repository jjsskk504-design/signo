import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'state/providers.dart';
import 'ui/screens/home_screen.dart';
import 'ui/screens/onboarding_screen.dart';
import 'l10n/strings.dart';
import 'ui/theme.dart';

class SignSwipeApp extends ConsumerWidget {
  const SignSwipeApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onboarded = ref.watch(settingsProvider.select((s) => s.onboarded));
    final lang = ref.watch(settingsProvider.select((s) => s.uiLanguage));
    return MaterialApp(
      title: 'SignSwipe',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(lang),
      darkTheme: AppTheme.dark(lang),
      locale: localeFor(lang),
      supportedLocales: [for (final l in appLanguages) localeFor(l)],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: onboarded ? const HomeScreen() : const OnboardingScreen(),
    );
  }
}
