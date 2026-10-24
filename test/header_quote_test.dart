import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sign_swipe/l10n/strings.dart';
import 'package:sign_swipe/state/header_quote.dart';

import 'support/pump_app.dart';

/// The quote under the name on home: one at random, never the one shown
/// just before (also across launches), a new one on coming back to home,
/// in every language, at a fixed height.
void main() {
  test('another quote than the last, every time', () {
    final random = Random(1);
    var last = 3;
    for (var i = 0; i < 200; i++) {
      final next = pickQuote(studyQuotes.length, last, random);
      expect(next, isNot(last));
      expect(next, inInclusiveRange(0, studyQuotes.length - 1));
      last = next;
    }
    expect({for (var i = 0; i < 300; i++) pickQuote(studyQuotes.length, null, random)}, hasLength(studyQuotes.length),
        reason: 'every quote can come up');
  });

  test('ten or more quotes, each in every language', () {
    expect(studyQuotes.length, greaterThanOrEqualTo(10));
    for (final q in studyQuotes) {
      expect(strings[q], isNotNull, reason: q);
    }
    expect(tr('ko', studyQuotes.first), '오늘도 새로운 간판이 새로운 세상을 알려줄 거예요.');
  });

  testWidgets('a launch shows another quote than the last launch, and home again shows another', (tester) async {
    HeaderQuoteNotifier.random = Random(7);
    await pumpApp(tester, prefs: {'headerQuote.last': 0});
    String shown() => tester.widget<RichText>(find.descendant(of: find.byKey(const ValueKey('header-quote')), matching: find.byType(RichText)).last).text.toPlainText();
    final first = shown();
    expect(first, isNot(contains(studyQuotes[0])), reason: 'not the last launch\'s');
    final prefs = await SharedPreferences.getInstance();
    expect(studyQuotes[prefs.getInt('headerQuote.last')!], first.replaceAll(RegExp('[“”]'), '').trim());

    final height = tester.getSize(find.byKey(const ValueKey('header-quote'))).height;
    final search = tester.getRect(find.byTooltip('Search signs'));
    await tester.tap(find.byKey(const ValueKey('tab-study')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tab-home')));
    await tester.pumpAndSettle();
    expect(shown(), isNot(first));
    expect(tester.getSize(find.byKey(const ValueKey('header-quote'))).height, height, reason: 'the header does not jump');
    expect(tester.getRect(find.byTooltip('Search signs')), search, reason: 'the buttons stay put');

    // Search still opens its page.
    await tester.tap(find.byTooltip('Search signs'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsWidgets);
  });

  for (final width in [320.0, 900.0]) {
    testWidgets('nothing overlaps at ${width.toInt()} wide', (tester) async {
      await pumpApp(tester, size: Size(width, 1200));
      final quote = tester.getRect(find.byKey(const ValueKey('header-quote')));
      final search = tester.getRect(find.byTooltip('Search signs'));
      final logo = tester.getRect(find.byKey(const ValueKey('brand-logo')));
      expect(logo.overlaps(search), isFalse);
      expect(quote.left, greaterThanOrEqualTo(logo.right));
      expect(quote.right, lessThanOrEqualTo(width));
      if (width > 500) expect(quote.right, lessThanOrEqualTo(search.left), reason: 'one line beside the buttons');
      expect(tester.takeException(), isNull);
    });
  }
}
