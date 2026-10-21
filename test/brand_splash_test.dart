import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/ui/screens/brand_splash.dart';
import 'package:sign_swipe/ui/widgets/signo_mark.dart';

import 'support/pump_app.dart';

/// Signo's launch: the system splash (deep green, the mark), then briefly
/// the app's own brand screen with the name and line, which gives way to
/// home as soon as the app is ready.
void main() {
  testWidgets('the brand screen: deep green, the mark, Signo, its line', (tester) async {
    await pumpApp(tester, splash: true, settle: false);
    await tester.pump();
    expect(find.byType(BrandSplash), findsOneWidget);
    expect(tester.widget<ColoredBox>(find.byKey(BrandSplash.backgroundKey)).color, BrandSplash.background);
    Finder inSplash(Finder f) => find.descendant(of: find.byType(BrandSplash), matching: f);
    expect(inSplash(find.byType(SignoMark)), findsOneWidget);
    expect(inSplash(find.text('Signo', findRichText: true)), findsOneWidget);
    expect(inSplash(find.text('Read the signs of the world')), findsOneWidget);
    expect(inSplash(find.text('SIGN RECOGNITION')), findsOneWidget);
  });

  testWidgets('it gives way to home once the app is ready, within a second', (tester) async {
    await pumpApp(tester, splash: true, settle: false);
    await tester.pump(const Duration(milliseconds: 1000));
    await tester.pumpAndSettle();
    expect(find.byType(BrandSplash), findsNothing);
    expect(find.text('Start swiping'), findsOneWidget);
  });

  test('Android: system splash with the deep green and the mark (12+), the same before 12', () {
    const res = 'android/app/src/main/res';
    for (final f in ['values-v31/styles.xml', 'values-night-v31/styles.xml']) {
      final xml = File('$res/$f').readAsStringSync();
      expect(xml, contains('android:windowSplashScreenBackground">@color/splash_background'), reason: f);
      expect(xml, contains('android:windowSplashScreenAnimatedIcon">@drawable/splash_icon'), reason: f);
    }
    for (final f in ['values/styles.xml', 'values-night/styles.xml']) {
      final xml = File('$res/$f').readAsStringSync();
      expect(xml, contains('@drawable/launch_background'), reason: f);
      expect(xml, contains('android:statusBarColor">@color/splash_background'), reason: f);
      expect(xml, contains('android:navigationBarColor">@color/splash_background'), reason: f);
    }
    expect(File('$res/values/colors.xml').readAsStringSync(), contains('#08110D'));
    expect(File('$res/drawable/launch_background.xml').readAsStringSync(), contains('@drawable/splash_icon'));
    expect(File('$res/drawable/launch_background.xml').readAsStringSync(), isNot(contains('white')));
  });
}
