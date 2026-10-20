import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/models/deck.dart';
import 'package:sign_swipe/models/sign_card.dart';
import 'package:sign_swipe/ui/widgets/card_faces.dart';
import 'package:sign_swipe/ui/widgets/swipe_deck.dart';

import 'support/pump_app.dart';

/// The counter and progress bar over the photo follow the cards memorized,
/// not the moves: 16 cards, swiped right (Know it) and left (back).
void main() {
  final deck = Deck(
    id: 'food',
    title: const {'en': 'Food & Cafés'},
    category: 'food',
    level: 1,
    icon: '🍜',
    cards: [
      for (var i = 1; i <= 16; i++)
        SignCard(id: 'c${i.toString().padLeft(2, '0')}', deckId: 'food', textKo: '가', romanization: 'ga', meaning: const {'en': 'x'}),
    ],
  );

  testWidgets('3/16 after three, kept going back, 4/16 for the fourth new card, the bar matches', (tester) async {
    await pumpApp(tester, decks: [deck], prefs: {'settings.v1': '{"onboarded":true,"haptics":false,"sessionSize":30,"dailyNewLimit":40}'});
    await tester.tap(find.text('Start swiping'));
    await tester.pumpAndSettle();

    String top() => (tester.widget(find.byType(CardFront).last) as CardFront).card.id;
    double bar() => tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value!;
    Future<void> right() async {
      await tester.drag(find.byKey(SwipeDeck.topCardKey), const Offset(300, 0));
      await tester.pumpAndSettle();
    }

    Future<void> left() async {
      await tester.drag(find.byKey(SwipeDeck.topCardKey), const Offset(-300, 0));
      await tester.pumpAndSettle();
    }

    expect(find.text('0/16'), findsOneWidget);
    final order = <String>[];
    for (var i = 0; i < 3; i++) {
      order.add(top());
      await right();
    }
    // 1.
    expect(find.text('3/16'), findsOneWidget);
    expect(bar(), closeTo(3 / 16, 1e-9));
    final fourth = top();

    // 2. Back twice: the count and the bar stay.
    await left();
    expect(top(), order[2]);
    await left();
    expect(top(), order[1]);
    expect(find.text('3/16'), findsOneWidget);
    expect(bar(), closeTo(3 / 16, 1e-9));

    // 3 and 4. Forward again: the cards already memorized are not shown
    // again, straight on to the next one to memorize; the count stays.
    await tester.tap(find.text('Know it'));
    await tester.pumpAndSettle();
    expect(top(), fourth);
    expect(find.text('3/16'), findsOneWidget);
    await left();
    expect(top(), order[2]);
    await right();
    expect(top(), fourth);
    expect(find.text('3/16'), findsOneWidget);

    // 5 and 6. The fourth card memorized for the first time.
    await right();
    expect(find.text('4/16'), findsOneWidget);
    expect(bar(), closeTo(4 / 16, 1e-9));

    // 7. On to the last card, back once, and on again to the end.
    for (var i = 4; i < 15; i++) {
      await right();
    }
    expect(find.text('15/16'), findsOneWidget);
    final last = top();
    await left();
    expect(find.text('15/16'), findsOneWidget);
    await right();
    expect(top(), last);
    await right();
    expect(find.text('Session complete'), findsOneWidget);
  });
}
