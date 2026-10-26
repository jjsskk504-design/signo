import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/models/deck.dart';
import 'package:sign_swipe/models/sign_card.dart';
import 'package:sign_swipe/ui/screens/celebration_screen.dart';
import 'package:sign_swipe/ui/screens/result_view.dart';

import 'support/pump_app.dart';

/// "Keep going" on the result screen keeps studying: once today's new
/// signs are done it goes on with more, like "Learn more signs" on home,
/// instead of quietly closing (QA H-1).
void main() {
  final deck = Deck(
    id: 'food',
    title: const {'en': 'Food & Cafés'},
    category: 'food',
    level: 1,
    icon: '🍜',
    cards: [
      for (var i = 1; i <= 12; i++)
        SignCard(id: 'c${i.toString().padLeft(2, '0')}', deckId: 'food', textKo: '가', romanization: 'ga', meaning: const {'en': 'x'}),
    ],
  );

  Future<void> finishSession(WidgetTester tester) async {
    while (find.text('I know it').evaluate().isNotEmpty && find.byType(ResultView).evaluate().isEmpty) {
      await tester.tap(find.text('I know it'));
      await tester.pumpAndSettle();
    }
    // Today's mission (reached at the daily goal, here the session's size),
    // when it shows, comes first.
    final celebration = find.byType(CelebrationScreen);
    if (celebration.evaluate().isNotEmpty) {
      await tester.tap(find.descendant(of: celebration, matching: find.text('Keep going')));
      await tester.pumpAndSettle();
    }
    if (find.byType(Dialog).evaluate().isNotEmpty) {
      await tester.tap(find.descendant(of: find.byType(Dialog), matching: find.text('Keep going')));
      await tester.pumpAndSettle();
    }
  }

  testWidgets('after today\'s new signs, Keep going starts more of them', (tester) async {
    await pumpApp(tester, decks: [deck], prefs: {'settings.v1': '{"onboarded":true,"haptics":false,"sessionSize":10,"dailyNewLimit":10}'});
    await startStudy(tester);
    expect(find.text('1 / 10'), findsOneWidget);

    await finishSession(tester);
    expect(find.text('Session complete'), findsOneWidget);

    await tester.tap(find.text('Keep going'));
    await tester.pumpAndSettle();
    expect(find.byType(ResultView), findsNothing);
    expect(find.text('1 / 2'), findsOneWidget, reason: 'the two signs left, studied as extra');
  });

  testWidgets('with nothing left at all, Keep going says so and goes home', (tester) async {
    await pumpApp(tester, decks: [deck], prefs: {'settings.v1': '{"onboarded":true,"haptics":false,"sessionSize":20,"dailyNewLimit":20}'});
    await startStudy(tester);
    await finishSession(tester);
    expect(find.text('Session complete'), findsOneWidget);

    await tester.tap(find.text('Keep going'));
    await tester.pump();
    expect(find.text("You've studied every sign for now."), findsWidgets);
    await tester.pumpAndSettle();
    expect(find.text('Start swiping').evaluate().isNotEmpty || find.text('Learn more signs').evaluate().isNotEmpty, isTrue);
  });
}
