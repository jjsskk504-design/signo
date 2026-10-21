import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/models/deck.dart';
import 'package:sign_swipe/models/sign_card.dart';
import 'package:sign_swipe/ui/screens/result_view.dart';

import 'support/pump_app.dart';

/// Home and the profile show the level's progress the same way (QA L-5:
/// home said "150 / 200 XP" and the profile "250 / 300 XP" for one level).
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

  testWidgets('12 new signs (120 XP, level 2): 20 / 200 XP on home and on the profile', (tester) async {
    await pumpApp(tester, decks: [deck], prefs: {'settings.v1': '{"onboarded":true,"haptics":false,"sessionSize":20,"dailyNewLimit":20}'});
    await tester.tap(find.text('Start swiping'));
    await tester.pumpAndSettle();
    while (find.byType(ResultView).evaluate().isEmpty) {
      await tester.tap(find.text('Know it'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Back to home'));
    await tester.pumpAndSettle();
    expect(find.text('20 / 200 XP'), findsWidgets, reason: 'home');

    await tester.tap(find.byKey(const ValueKey('tab-profile')));
    await tester.pumpAndSettle();
    expect(find.text('20 / 200 XP'), findsOneWidget, reason: 'profile');
    expect(find.text('120 / 300 XP'), findsNothing);
    expect(find.text('120 XP'), findsOneWidget, reason: 'the total still shows');
  });
}
