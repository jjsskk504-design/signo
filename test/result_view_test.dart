import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/models/deck.dart';
import 'package:sign_swipe/models/sign_card.dart';
import 'package:sign_swipe/state/providers.dart';
import 'package:sign_swipe/ui/screens/card_detail_page.dart';

import 'support/pump_app.dart';

/// The result screen: the real counts side by side, the measured session,
/// when the next review comes, and the signs to review, which open their
/// page; "See all" past the first three; on a phone too.
void main() {
  final deck = Deck(id: 'food', title: const {'en': 'Food'}, category: 'food', level: 1, icon: '', cards: [
    for (var i = 1; i <= 6; i++)
      SignCard(id: 'c$i', deckId: 'food', textKo: '간판$i', romanization: 'ganpan$i', meaning: {'en': 'sign $i'}),
  ]);

  Future<void> finish(WidgetTester tester, {required int later, Size size = const Size(420, 1600), bool korean = false}) async {
    var now = DateTime(2026, 10, 24, 9);
    String t(String en, String ko) => korean ? ko : en;
    await pumpApp(tester, decks: [deck], size: size, overrides: [clockProvider.overrideWithValue(() => now)], prefs: {
      'settings.v1': '{"onboarded":true,"haptics":false,"sessionSize":20,"dailyNewLimit":20${korean ? ',"uiLanguage":"ko"' : ''}}',
    });
    await startStudy(tester, korean ? find.text('스와이프 학습').first : null);
    // Signs not known (the panel no longer has a button for it; earlier
    // sessions and records still have them).
    for (var i = 0; i < later; i++) {
      sessionNotifier(tester).answer(known: false, flipped: false);
      await tester.pumpAndSettle();
    }
    // Six signs, under the daily goal of 20: no mission screen on the way.
    for (var i = 0; i < 30 && find.text(t('Session complete', '학습 완료')).evaluate().isEmpty; i++) {
      now = now.add(const Duration(seconds: 5));
      await tester.tap(find.text(t('I know it', '아는 간판')));
      await tester.pumpAndSettle();
      final dialog = find.byType(Dialog);
      if (dialog.evaluate().isNotEmpty) {
        await tester.tap(find.descendant(of: dialog, matching: find.text(t('Keep going', '계속하기'))));
        await tester.pumpAndSettle();
      }
    }
  }

  testWidgets('the counts, the session, the next review and the signs to review', (tester) async {
    await finish(tester, later: 4);
    expect(find.text('Nice work!', findRichText: true), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('result-known')), matching: find.text('2')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('result-review')), matching: find.text('4')), findsOneWidget);
    expect(find.byKey(const ValueKey('session-time-summary')), findsOneWidget);
    // When the earliest of them comes back, from the real schedule.
    final next = find.byKey(const ValueKey('result-next-review'));
    await tester.ensureVisible(next);
    expect(find.descendant(of: next, matching: find.textContaining('Next review starts', findRichText: true)), findsOneWidget);

    // Three shown, the fourth after See all.
    final all = find.byKey(const ValueKey('result-review-all'));
    await tester.ensureVisible(all);
    await tester.pumpAndSettle();
    final rows = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('result-review-c'));
    expect(rows, findsNWidgets(3));
    await tester.tap(all);
    await tester.pumpAndSettle();
    expect(rows, findsNWidgets(4));

    // A sign to review opens its page.
    await tester.ensureVisible(rows.first);
    await tester.pumpAndSettle();
    await tester.tap(rows.first);
    await tester.pumpAndSettle();
    expect(find.byType(CardDetailPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('on a phone the counts keep their whole labels', (tester) async {
    // An iPhone's width in Korean: "알았어요" and "복습할 카드" whole, not "알았어…".
    await finish(tester, later: 1, size: const Size(375, 1600), korean: true);
    expect(find.text('학습 완료'), findsOneWidget);
    for (final key in ['result-known', 'result-review']) {
      final texts = find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(RichText));
      expect(texts, findsWidgets);
      for (final p in tester.renderObjectList<RenderParagraph>(texts)) {
        expect(p.didExceedMaxLines, isFalse, reason: '"${p.text.toPlainText()}" is cut short in $key');
      }
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('on a narrow phone nothing overflows', (tester) async {
    await finish(tester, later: 1, size: const Size(320, 1600));
    expect(find.byKey(const ValueKey('result-known')), findsOneWidget);
    expect(find.byKey(const ValueKey('result-review-all')), findsNothing, reason: 'one sign: no See all');
    expect(tester.takeException(), isNull);
  });
}
