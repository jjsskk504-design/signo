import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/scan/scan_page.dart';
import 'package:sign_swipe/ui/screens/tabs.dart';
import 'package:sign_swipe/ui/screens/wordbook_page.dart';

import 'support/pump_app.dart';

/// The study page: the signs by difficulty, the study figures (today, in
/// all, the streak), 간판 바로 인식하기 into the camera, and the word book,
/// which left the tab bar for here and the Me tab.
void main() {
  Future<void> scrollTo(WidgetTester tester, String key) async {
    await tester.scrollUntilVisible(find.byKey(ValueKey(key)), 200,
        scrollable: find.descendant(of: find.byType(StudyTab), matching: find.byType(Scrollable)).first);
    await tester.pumpAndSettle();
  }

  testWidgets('the study page has the difficulty cards, the figures and its buttons, in that order', (tester) async {
    await pumpApp(tester, size: const Size(400, 2400));
    await tester.tap(find.byKey(const ValueKey('tab-study')));
    await tester.pumpAndSettle();
    final library = tester.getRect(find.byKey(const ValueKey('difficulty-library')));
    final stats = tester.getRect(find.byKey(const ValueKey('study-stats')));
    final read = tester.getRect(find.byKey(const ValueKey('read-sign')));
    expect(library.bottom, lessThanOrEqualTo(stats.top));
    expect(stats.bottom, lessThanOrEqualTo(read.top));
    for (final (key, label) in [('stat-today', 'Studied today'), ('stat-total', 'Studied in all'), ('stat-streak', 'Day streak')]) {
      expect(find.descendant(of: find.byKey(ValueKey(key)), matching: find.text(label)), findsOneWidget);
    }
    expect(find.descendant(of: find.byKey(const ValueKey('stat-today')), matching: find.text('0 studied')), findsOneWidget);
    expect(find.text('Read a sign now'), findsOneWidget);
  });

  testWidgets('the figures are the real ones: two signs studied through 집중 학습', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('tab-study')));
    await tester.pumpAndSettle();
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

    await tester.tap(find.byKey(const ValueKey('tab-study')));
    await tester.pumpAndSettle();
    Finder at(String key, String text) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.text(text));
    expect(at('stat-today', '2 studied'), findsOneWidget);
    expect(at('stat-total', '2 studied'), findsOneWidget);
    expect(at('stat-streak', '1 day'), findsOneWidget);
  });

  testWidgets('간판 바로 인식하기 opens the camera page', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('tab-study')));
    await tester.pumpAndSettle();
    await scrollTo(tester, 'read-sign');
    await tester.tap(find.byKey(const ValueKey('read-sign')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(ScanPage), findsOneWidget);
  });

  testWidgets('the word book opens from the study page and from Me, with a way back', (tester) async {
    await pumpApp(tester);
    expect(find.byKey(const ValueKey('tab-wordbook')), findsNothing, reason: 'no longer in the tab bar');
    await tester.tap(find.byKey(const ValueKey('tab-study')));
    await tester.pumpAndSettle();
    await scrollTo(tester, 'study-wordbook');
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
      await pumpApp(tester, size: Size(width, 1600));
      await tester.tap(find.byKey(const ValueKey('tab-study')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
