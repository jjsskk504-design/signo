import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sign_swipe/state/providers.dart';

import 'pump_app.dart';

void main() {
  testWidgets('pumpApp starts the real app on the home screen by default', (tester) async {
    await pumpApp(tester);
    expect(find.byType(MaterialApp), findsOneWidget);
    expect(find.byKey(const ValueKey('tab-home')), findsOneWidget);
  });

  testWidgets('pumpApp can start on onboarding', (tester) async {
    await pumpApp(tester, onboarded: false);
    expect(find.text('Choose your language'), findsOneWidget);
  });

  testWidgets('pumpApp hands overrides and stored values to the app', (tester) async {
    await pumpApp(
      tester,
      prefs: {'unrelated.key': 'kept'},
      overrides: [studyLanguageOverride('ja')],
    );
    final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
    expect(container.read(settingsProvider).uiLanguage, 'ja');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('unrelated.key'), 'kept');
  });
}

/// An override showing that pumpApp passes overrides through: the app
/// language comes from settings, so overriding the store's value is visible.
Override studyLanguageOverride(String lang) => settingsProvider.overrideWith(() => _FixedLanguage(lang));

class _FixedLanguage extends SettingsNotifier {
  _FixedLanguage(this.lang);
  final String lang;

  @override
  build() => super.build().copyWith(uiLanguage: lang, onboarded: true);
}
