import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sign_swipe/scan/area_callout.dart';
import 'package:sign_swipe/scan/sign_ai.dart';
import 'package:sign_swipe/scan/sign_reader.dart';
import 'package:sign_swipe/state/providers.dart';

/// How a reading is shown: Korean with the analysis's own romanization, a
/// sign in Latin letters with its Hangul spelling and no Korean handling,
/// and the device's own reading said to be that, not Gemini's.
void main() {
  test("a reading's language and how to say it", () {
    const twoScripts = SignReading(status: 'ok', text: '커피숍\nCOFFEE SHOP', reading: 'keopisyop', meaning: 'coffee shop');
    expect(readingLanguage(twoScripts), 'ko', reason: 'Hangul in it: Korean');
    expect(readingSaid(twoScripts), 'keopisyop');
    const brand = SignReading(status: 'ok', text: 'ILLIYOON', reading: 'illiyun', hangul: '일리윤', meaning: 'ILLIYOON');
    expect(readingLanguage(brand), 'en');
    expect(readingSaid(brand), '일리윤', reason: 'the Hangul spelling, not a romanization');
    expect(readingSaid(const SignReading(status: 'ok', text: 'MOONLIGHT', meaning: 'Moonlight')), isNull);
    expect(readingSaid(const SignReading(status: 'ok', text: '약국', meaning: 'Pharmacy')), isNull, reason: 'left to the device');
    expect(readingLanguage(const SignReading(status: 'ok', text: '24', meaning: '24')), isNull);
  });

  Future<void> show(WidgetTester tester, Widget child) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: MaterialApp(home: Scaffold(body: child)),
    ));
    await tester.pump();
  }

  String said(WidgetTester tester) => tester.widget<Text>(find.byKey(const ValueKey('callout-said'))).data!;

  testWidgets("Korean: the analysis's romanization when given, the device's otherwise, and a pronunciation button", (tester) async {
    await show(tester, const AreaCallout(text: '금연', lang: 'ko', target: 'en', translation: 'No smoking', said: 'geum-yeon (Gemini)'));
    expect(said(tester), 'geum-yeon (Gemini)');
    expect(find.byTooltip('Play pronunciation'), findsOneWidget);
    await show(tester, const AreaCallout(text: '금연', lang: 'ko', target: 'en', translation: 'No smoking'));
    expect(said(tester), 'geumyeon');
  });

  testWidgets('a sign in Latin letters: its Hangul spelling, no Korean handling', (tester) async {
    await show(tester, const AreaCallout(text: 'ILLIYOON', lang: 'en', target: 'ko', translation: 'ILLIYOON (skincare brand)', said: '일리윤'));
    expect(said(tester), '일리윤');
    expect(find.byTooltip('Play pronunciation'), findsNothing);
    await show(tester, const AreaCallout(text: 'MOONLIGHT', lang: 'en', target: 'ko', translation: 'Moonlight'));
    expect(find.byKey(const ValueKey('callout-said')), findsNothing, reason: 'nothing made up');
    expect(find.byTooltip('Play pronunciation'), findsNothing);
  });

  testWidgets("the device's own reading is said to be that, with why Gemini didn't read it", (tester) async {
    await show(tester, const DeviceOcrNote(why: noAnalysisKey));
    expect(find.text('Read by the text recognition on this device, not by Gemini AI.'), findsOneWidget);
    expect(find.text(noAnalysisKey), findsOneWidget);
    await show(tester, const DeviceOcrNote());
    expect(find.byIcon(Icons.cloud_off_rounded), findsNothing);
  });
}
