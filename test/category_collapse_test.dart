import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/models/deck.dart';
import 'package:sign_swipe/models/sign_card.dart';
import 'package:sign_swipe/ui/screens/deck_page.dart';

import 'support/pump_app.dart';

/// The categories' fold: every category card at first; Show less puts one
/// summary card in their place (never both, never neither), with the real
/// totals; Show categories brings the cards back, as often as pressed.
void main() {
  const ids = ['spots', 'food', 'menu', 'transit', 'notices', 'pay', 'services', 'medical', 'travel'];
  final decks = [
    for (final id in ids)
      Deck(id: id, title: {'en': 'Deck $id'}, category: id, level: 1, icon: '', cards: [
        SignCard(id: '$id-1', deckId: id, textKo: '가', romanization: 'ga', meaning: const {'en': 'x'}),
      ]),
  ];
  // Two of the nine signs studied.
  final studied = {
    for (final id in ['spots-1', 'food-1']) id: {'cardId': id, 'box': 3, 'state': 'review', 'reviewCount': 1},
  };

  int cards() => find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('category-card-')).evaluate().length;
  final button = find.byKey(const ValueKey('collection-all'));
  final summary = find.byKey(const ValueKey('categories-summary'));

  Future<void> press(WidgetTester tester) async {
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  for (final width in [420.0, 360.0, 900.0]) {
    testWidgets('fold and unfold, again and again, at ${width.toInt()} wide', (tester) async {
      await pumpApp(tester, decks: decks, size: Size(width, 4000), prefs: {'progress.v1': jsonEncode(studied)});
      await tester.tap(find.byKey(const ValueKey('tab-study')));
      await tester.pumpAndSettle();

      // 1. At first every category shows, with Show less.
      expect(cards(), 9);
      expect(summary, findsNothing);
      expect(find.descendant(of: button, matching: find.text('Show less')), findsOneWidget);
      expect(find.descendant(of: button, matching: find.byIcon(Icons.expand_less)), findsOneWidget);

      for (var round = 0; round < 3; round++) {
        // 2. Folded: the summary card instead of the cards.
        await press(tester);
        expect(cards(), 0);
        expect(find.text('My Signs'), findsNothing);
        expect(summary, findsOneWidget);
        expect(find.descendant(of: button, matching: find.text('Show categories')), findsOneWidget);
        expect(find.descendant(of: button, matching: find.byIcon(Icons.expand_more)), findsOneWidget);
        // 5. Its totals are the real ones: 2 of 9 signs, 22%.
        expect(find.descendant(of: summary, matching: find.text('All categories')), findsOneWidget);
        expect(find.descendant(of: summary, matching: find.text('2 signs / goal 9')), findsOneWidget);
        expect(find.descendant(of: summary, matching: find.text('22%')), findsOneWidget);
        expect(find.descendant(of: summary, matching: find.text('+5')), findsOneWidget, reason: 'four icons, then the rest');

        // 3. Unfolded: the cards again, no summary.
        await press(tester);
        expect(cards(), 9);
        expect(summary, findsNothing);
      }
      // 6. Nothing overflows.
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a tap on the summary unfolds; its arrow opens the collection by category', (tester) async {
    await pumpApp(tester, decks: decks, size: const Size(420, 4000));
    await tester.tap(find.byKey(const ValueKey('tab-study')));
    await tester.pumpAndSettle();
    await press(tester);
    await tester.tap(find.byKey(const ValueKey('categories-summary-open')));
    await tester.pumpAndSettle();
    expect(find.text('Collection by category'), findsOneWidget);
    expect(cards(), 0, reason: 'still folded under the sheet');
    await tester.tapAt(const Offset(200, 20));
    await tester.pumpAndSettle();

    await tester.tap(find.descendant(of: summary, matching: find.text('All categories')));
    await tester.pumpAndSettle();
    expect(cards(), 9);
  });

  testWidgets('the state holds across opening a category', (tester) async {
    await pumpApp(tester, decks: decks, size: const Size(420, 4000));
    await tester.tap(find.byKey(const ValueKey('tab-study')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('category-card-spots')));
    await tester.pumpAndSettle();
    expect(find.byType(DeckPage), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(cards(), 9);
    await press(tester);
    expect(summary, findsOneWidget);
  });
}
