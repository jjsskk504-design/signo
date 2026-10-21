import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/models/deck.dart';
import 'package:sign_swipe/models/sign_card.dart';
import 'package:sign_swipe/ui/screens/deck_page.dart';

import 'support/pump_app.dart';

/// One sign is "1 sign", not "1 signs" (QA L-2), on home, the study tab and
/// a category's page.
void main() {
  final deck = Deck(
    id: 'menu',
    title: const {'en': 'Menus & Ordering'},
    category: 'menu',
    level: 1,
    icon: '🧾',
    cards: const [SignCard(id: 'm1', deckId: 'menu', textKo: '메뉴', romanization: 'menyu', meaning: {'en': 'Menu'})],
  );

  testWidgets('a deck of one sign', (tester) async {
    await pumpApp(tester, decks: [deck]);
    tester.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute<void>(builder: (_) => const DeckPage(deckId: 'menu')));
    await tester.pumpAndSettle();
    expect(find.text('1 sign'), findsOneWidget);
    expect(find.text('1 signs'), findsNothing);
  });

  testWidgets('one sign collected toward a goal', (tester) async {
    await pumpApp(tester, decks: [deck]);
    await tester.tap(find.text('Start swiping'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Know it'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back to home'));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 signs'), findsNothing, reason: 'home');
    await tester.tap(find.byKey(const ValueKey('tab-study')));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 signs'), findsNothing, reason: 'study tab');
    expect(find.textContaining('1 sign / goal'), findsWidgets);
  });
}
