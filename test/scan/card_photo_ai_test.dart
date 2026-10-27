import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sign_swipe/models/sign_card.dart';
import 'package:sign_swipe/models/sign_photo.dart';
import 'package:sign_swipe/scan/photo_explorer.dart';
import 'package:sign_swipe/scan/quality/frame_analyzer.dart';
import 'package:sign_swipe/scan/sign_ai.dart';
import 'package:sign_swipe/state/providers.dart';
import 'package:sign_swipe/ui/screens/card_photo_page.dart';

/// Photo analysis of a study card's photo with the sign analysis: drag an
/// area, it is read on the server (here a stand-in), the reading and its
/// question show; areas read stay listed; failures and the card's own
/// answer are handled; without the analysis, the photo's own readings.
void main() {
  // The app's "금연" (No smoking) photo, 356 × 266, and its own reading.
  const photo = SignPhoto(key: 'notice-geumyeon', asset: 'assets/cards/notices/notice-geumyeon.jpg', width: 356, height: 266, areas: [
    PhotoAreaInfo(box: NRect(.4438, .391, .3876, .2707), text: '금연', lang: 'ko', translations: {'en': 'No smoking (from the photo)'}),
  ]);
  const signBox = NRect(.42, .37, .43, .31);
  const otherBox = NRect(.2, .4, .22, .32);
  const card = SignCard(id: 'c', deckId: 'notices', textKo: '출구', romanization: 'chulgu', meaning: {'en': 'Exit'});
  const answerCard = SignCard(id: 'g', deckId: 'notices', textKo: '금연', romanization: 'geumyeon', meaning: {'en': 'No smoking'});

  Map<String, dynamic> reading(String text, String meaning) => {
        'status': 'ok', 'text': text, 'reading': '', 'meaning': meaning, 'signType': 'Warning',
        'explanation': 'Smoking is not allowed here.',
        'quiz': {'text': text, 'answer': meaning, 'choices': ['Exit', meaning, 'Open now']},
      };

  late List<Map<String, dynamic>> sent;

  Future<void> open(WidgetTester tester, {required List<http.Response Function()> replies, SignCard shown = card}) async {
    sent = [];
    SharedPreferences.setMockInitialValues({'settings.v1': '{"onboarded":true,"haptics":false}'});
    final prefs = await SharedPreferences.getInstance();
    var n = 0;
    final ai = SignAi('http://server', client: MockClient((req) async {
      sent.add(jsonDecode(req.body) as Map<String, dynamic>);
      return replies[n++ % replies.length]();
    }));
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs), signAiProvider.overrideWithValue(ai)],
      child: MaterialApp(home: CardPhotoPage(card: shown, photo: photo)),
    ));
    await tester.pumpAndSettle();
  }

  http.Response json(Object body, [int status = 200]) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json; charset=utf-8'});

  /// Drags over [box] of the photo (0–1), at the zoom shown, and waits for
  /// the reading (cutting the area out runs for real).
  Future<void> dragOver(WidgetTester tester, NRect box) async {
    final stage = tester.getRect(find.byType(InteractiveViewer));
    final k = (stage.width / photo.width) < (stage.height / photo.height) ? stage.width / photo.width : stage.height / photo.height;
    final fitted = Size(photo.width * k, photo.height * k);
    final origin = stage.topLeft + Offset((stage.width - fitted.width) / 2, (stage.height - fitted.height) / 2);
    Offset at(double x, double y) => origin + Offset(x * fitted.width, y * fitted.height);
    // Back to the whole photo first, so the box is where it is drawn.
    final whole = find.byKey(const ValueKey('selection-clear'));
    if (whole.evaluate().isNotEmpty) {
      await tester.tap(whole);
      await tester.pumpAndSettle();
    }
    final g = await tester.startGesture(at(box.left, box.top));
    for (var t = 1; t <= 4; t++) {
      await g.moveTo(Offset.lerp(at(box.left, box.top), at(box.left + box.width, box.top + box.height), t / 4)!);
      await tester.pump();
    }
    await g.up();
    await tester.pump();
    for (var i = 0; i < 40 && find.byKey(const ValueKey('photo-reading')).evaluate().isNotEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  testWidgets('a clear sign: read by the analysis, with its meaning, note and question', (tester) async {
    await open(tester, replies: [() => json(reading('금연', 'No smoking'))]);
    expect(find.text('Drag over the text you want to analyze.'), findsWidgets);
    await dragOver(tester, signBox);
    expect(sent, hasLength(1), reason: 'the analysis was asked');
    expect(sent.single['lang'], 'en');
    expect(find.text('금연'), findsWidgets);
    expect(find.text('No smoking'), findsWidgets);
    expect(find.text('No smoking (from the photo)'), findsNothing, reason: "the analysis's reading, not the photo's");
    expect(find.text('Smoking is not allowed here.'), findsOneWidget);
    expect(find.byKey(const ValueKey('sign-type')), findsOneWidget);
    expect(find.text('Read by Gemini AI. It can be wrong.'), findsOneWidget);
    expect(find.byKey(const ValueKey('saved-reading')), findsNothing, reason: 'a live reading is not called saved');
    // A warning names no shop or brand: no shop details.
    expect(find.byKey(const ValueKey('sign-details')), findsNothing);

    // The question: the answer is the meaning read.
    await tester.ensureVisible(find.byKey(const ValueKey('quiz-choice-Exit')));
    await tester.tap(find.byKey(const ValueKey('quiz-choice-Exit')));
    await tester.pumpAndSettle();
    expect(find.text('The answer is “No smoking”.'), findsOneWidget);
  });

  testWidgets('an English brand sign: its name, Hangul reading, kind and main products', (tester) async {
    await open(tester, replies: [
      () => json({
            ...reading('ILLIYOON', 'ILLIYOON (a skincare brand)'),
            'signType': 'Brand name',
            'name': 'ILLIYOON',
            'hangul': '일리윤',
            'knownPlace': true,
            'placeType': 'Skincare brand',
            'offerings': ['Moisturizing cream', 'Body lotion'],
          }),
    ]);
    await dragOver(tester, signBox);
    expect(find.byKey(const ValueKey('sign-details')), findsOneWidget);
    expect(find.text('Sign name'), findsOneWidget);
    expect(find.text('ILLIYOON'), findsWidgets);
    expect(find.text('Read in Hangul'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('detail-hangul')), matching: find.text('일리윤')), findsOneWidget);
    expect(find.text('Skincare brand'), findsOneWidget);
    expect(find.text('Moisturizing cream · Body lotion'), findsOneWidget);
    expect(find.byKey(const ValueKey('detail-unverified')), findsNothing, reason: 'a brand Gemini knows');
    // Its Hangul spelling under it, and no Korean handling of Latin letters.
    expect(tester.widget<Text>(find.byKey(const ValueKey('callout-said'))).data, '일리윤');
    expect(find.byTooltip('Play pronunciation'), findsNothing);
  });

  testWidgets("a Korean sign: the analysis's own romanization under it", (tester) async {
    await open(tester, replies: [() => json({...reading('금연', 'No smoking'), 'reading': 'geum-yeon (from Gemini)'})]);
    await dragOver(tester, signBox);
    expect(tester.widget<Text>(find.byKey(const ValueKey('callout-said'))).data, 'geum-yeon (from Gemini)');
    expect(find.byTooltip('Play pronunciation'), findsOneWidget);
  });

  testWidgets("a brand Gemini doesn't know: its name only, the rest marked to check", (tester) async {
    await open(tester, replies: [
      () => json({...reading('MOONLIGHT', 'Moonlight'), 'name': 'MOONLIGHT', 'knownPlace': false}),
    ]);
    await dragOver(tester, signBox);
    expect(find.byKey(const ValueKey('detail-name')), findsOneWidget);
    expect(find.byKey(const ValueKey('detail-hangul')), findsNothing, reason: 'no reading given, none made up');
    expect(find.byKey(const ValueKey('detail-type')), findsNothing);
    expect(find.byKey(const ValueKey('detail-offerings')), findsNothing);
    expect(find.byKey(const ValueKey('detail-unverified')), findsOneWidget);
  });

  testWidgets('one area after another, each read, all listed to look at again; clear the selection', (tester) async {
    await open(tester, replies: [() => json(reading('금연', 'No smoking')), () => json(reading('카페', 'Cafe'))]);
    await dragOver(tester, signBox);
    await dragOver(tester, otherBox);
    expect(sent, hasLength(2));
    expect(find.byKey(const ValueKey('photo-history')), findsOneWidget);
    expect(find.text('1. 금연'), findsOneWidget);
    expect(find.text('2. 카페'), findsOneWidget);
    expect(find.text('Cafe'), findsWidgets);
    // The first again, without reading it again.
    await tester.tap(find.text('1. 금연'));
    await tester.pumpAndSettle();
    expect(find.text('No smoking'), findsWidgets);
    expect(sent, hasLength(2));
    // Clearing the selection: back to the hint, the list kept.
    await tester.tap(find.byKey(const ValueKey('selection-clear')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('selection')), findsNothing);
    expect(find.text('1. 금연'), findsOneWidget);
  });

  testWidgets("the card's own answer stays hidden until asked for", (tester) async {
    await open(tester, shown: answerCard, replies: [() => json(reading('금연', 'No smoking'))]);
    await dragOver(tester, signBox);
    expect(find.text('This is the sign on the card. Try reading it first.'), findsOneWidget);
    expect(find.text('No smoking'), findsNothing);
    await tester.tap(find.text('Show reading'));
    await tester.pumpAndSettle();
    expect(find.text('No smoking'), findsWidgets);
  });

  testWidgets("unreadable, not a sign, or a failure: said as such, nothing made up", (tester) async {
    await open(tester, replies: [
      () => json({'status': 'no_text'}),
      () => json({'status': 'not_a_sign'}),
      () => json({'error': 'ai_rate_limited'}, 429),
      () => json({'error': 'ai_timeout'}, 504),
      () => json({'error': 'ai_busy'}, 503),
      () => json({'error': 'ai_failed'}, 502),
      () => json({'error': 'ai_malformed'}, 502),
      () => json({'error': 'ai_key_refused'}, 502),
    ]);
    for (final message in [
      "The text in the selected area couldn't be read for sure. Select the letters again.",
      'No sign was found in the selected area. Take the photo again so the sign shows clearly.',
      'AI usage is high right now. Try again in a moment.',
      'The analysis took too long. Try again.',
      'The AI server is busy. Try again in a moment.',
      "Couldn't analyze the photo. Try again.",
      "Couldn't analyze the photo. Try again.",
      // A key set but refused is an error, not a quiet switch to the saved reading.
      "The analysis server's Gemini key was refused. Check the key set on the server.",
    ]) {
      await dragOver(tester, signBox);
      expect(find.text(message), findsOneWidget);
      expect(find.byKey(const ValueKey('selection')), findsNothing);
      expect(find.byKey(const ValueKey('sign-quiz')), findsNothing);
      // The view stays as it was: no zooming into an area with no reading.
      expect(tester.state<PhotoExplorerState>(find.byType(PhotoExplorer)).transform.value.getMaxScaleOnAxis(), 1);
    }
  });

  testWidgets("without the analysis (no key on the server), the photo's own reading", (tester) async {
    await open(tester, replies: [() => json({'error': 'ai_not_configured'}, 503)]);
    await dragOver(tester, signBox);
    expect(sent, hasLength(1));
    expect(find.text('No smoking (from the photo)'), findsWidgets);
    expect(find.text('Read by Gemini AI. It can be wrong.'), findsNothing);
    // Said to be the saved reading, and why Gemini didn't read it.
    expect(find.text("Saved reading from the app's photo data, not a live Gemini analysis."), findsOneWidget);
    expect(find.text('Gemini analysis is off: no Gemini API key is set on the server.'), findsOneWidget);
  });
}
