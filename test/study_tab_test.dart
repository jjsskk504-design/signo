import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/scan/scan_page.dart';
import 'package:sign_swipe/ui/screens/wordbook_page.dart';

import 'support/pump_app.dart';

/// Home ends with the collection's totals, the study figures (today, in all,
/// the streak), 간판 바로 인식하기 into the camera and the word book; the
/// study tab has the signs by difficulty, then the categories.
void main() {
  testWidgets('home: the collection, then the figures and the buttons, in that order', (tester) async {
    await pumpApp(tester, size: const Size(400, 3200));
    final collection = tester.getRect(find.text('My sign collection'));
    final stats = tester.getRect(find.byKey(const ValueKey('study-stats')));
    final read = tester.getRect(find.byKey(const ValueKey('read-sign')));
    final words = tester.getRect(find.byKey(const ValueKey('study-wordbook')));
    expect(collection.bottom, lessThanOrEqualTo(stats.top));
    expect(stats.bottom, lessThanOrEqualTo(read.top));
    expect(read.bottom, lessThanOrEqualTo(words.top));
    expect(find.byKey(const ValueKey('collection-all')), findsNothing, reason: 'the categories are on the study tab');
    for (final (key, label) in [('study-today', 'Studied today'), ('study-total', 'Studied in all'), ('study-streak', 'Day streak')]) {
      expect(find.descendant(of: find.byKey(ValueKey(key)), matching: find.text(label)), findsOneWidget);
    }
    expect(find.descendant(of: find.byKey(const ValueKey('study-today')), matching: find.text('0 studied')), findsOneWidget);
    expect(find.text('Read a sign now'), findsOneWidget);
  });

  testWidgets('the study tab: the signs by difficulty, then the categories', (tester) async {
    await pumpApp(tester, size: const Size(400, 3200));
    await openStudy(tester);
    final library = tester.getRect(find.byKey(const ValueKey('difficulty-library')));
    final categories = tester.getRect(find.byKey(const ValueKey('categories-summary')));
    expect(library.bottom, lessThanOrEqualTo(categories.top));
    expect(find.byKey(const ValueKey('study-stats')), findsNothing, reason: 'on home now');
    expect(find.text('My sign collection'), findsNothing, reason: 'its totals stay on home');
  });

  testWidgets('the figures are the real ones: two signs studied through 집중 학습', (tester) async {
    await pumpApp(tester);
    await openStudy(tester);
    await tester.tap(find.byKey(const ValueKey('focus-easy')));
    await tester.pumpAndSettle();
    expect(sessionSigns(tester), hasLength(2));
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text('I know it'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Session complete'), findsOneWidget);
    await tester.tap(find.text('Back to home'));
    await tester.pumpAndSettle();

    await scrollHome(tester, find.byKey(const ValueKey('study-stats')));
    Finder at(String key, String text) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.text(text));
    expect(at('study-today', '2 studied'), findsOneWidget);
    expect(at('study-total', '2 studied'), findsOneWidget);
    expect(at('study-streak', '1 day'), findsOneWidget);
  });

  testWidgets('간판 바로 인식하기 opens the camera page', (tester) async {
    await pumpApp(tester);
    await scrollHome(tester, find.byKey(const ValueKey('read-sign')));
    await tester.tap(find.byKey(const ValueKey('read-sign')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(ScanPage), findsOneWidget);
  });

  testWidgets('the word book opens from home and from Me, with a way back', (tester) async {
    await pumpApp(tester);
    expect(find.byKey(const ValueKey('tab-wordbook')), findsNothing, reason: 'not in the tab bar');
    await scrollHome(tester, find.byKey(const ValueKey('study-wordbook')));
    await tester.tap(find.byKey(const ValueKey('study-wordbook')));
    await tester.pumpAndSettle();
    expect(find.byType(WordbookPage), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('wordbook-back')));
    await tester.pumpAndSettle();
    expect(find.byType(WordbookPage), findsNothing);

    await tester.tap(find.byKey(const ValueKey('tab-profile')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('profile-wordbook')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('profile-wordbook')));
    await tester.pumpAndSettle();
    expect(find.byType(WordbookPage), findsOneWidget);
  });

  for (final width in [320.0, 360.0, 900.0]) {
    testWidgets('nothing overflows at ${width.toInt()} wide', (tester) async {
      await pumpApp(tester, size: Size(width, 3200));
      await openStudy(tester);
      expect(tester.takeException(), isNull);
    });
  }
}
