import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sign_swipe/models/settings.dart';

import 'support/pump_app.dart';

/// The app is dark by default, as the web prototype shows it, and the
/// screen theme can be chosen in settings: dark, light or as the device.
void main() {
  Brightness brightness(WidgetTester tester) => Theme.of(tester.element(find.text('SignSwipe').first)).brightness;

  testWidgets('dark by default, whatever the device is set to', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await pumpApp(tester);
    expect(brightness(tester), Brightness.dark);
  });

  testWidgets('light, and as the device, can be chosen in settings and are kept', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('tab-profile')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Light'));
    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    final stored = jsonDecode((await SharedPreferences.getInstance()).getString('settings.v1')!) as Map<String, dynamic>;
    expect(AppSettings.fromJson(stored).theme, 'light');
    expect(Theme.of(tester.element(find.text('Light'))).brightness, Brightness.light);

    await tester.tap(find.text('Device'));
    await tester.pumpAndSettle();
    expect(Theme.of(tester.element(find.text('Device'))).brightness, Brightness.dark, reason: 'the device is dark');
  });

  test('settings saved before the choice existed read as dark', () {
    expect(AppSettings.fromJson(const {'onboarded': true}).theme, 'dark');
  });
}
