import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/models/deck.dart';
import 'package:sign_swipe/models/sign_card.dart';
import 'package:sign_swipe/ui/screens/deck_page.dart';

import 'support/pump_app.dart';

/// The categories' button: See all shows them all, Show less folds every
/// card away leaving the title, Show categories brings them all back, as
/// often as it is pressed; the state holds across opening a category.
void main() {
  const ids = ['spots', 'food', 'menu', 'transit', 'notices', 'pay', 'services', 'medical', 'travel'];
  final decks = [
    for (final id in ids)
      Deck(id: id, title: {'en': 'Deck $id'}, category: id, level: 1, icon: '', cards: [
        SignCard(id: '$id-1', deckId: id, textKo: '가', romanization: 'ga', meaning: const {'en': 'x'}),
      ]),
  ];

  int cards() => find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('category-card-')).evaluate().length;
  final button = find.byKey(const ValueKey('collection-all'));

  Future<void> press(WidgetTester tester) async {
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  testWidgets('see all, fold, unfold, again and again', (tester) async {
    await pumpApp(tester, decks: decks, size: const Size(420, 4000));
    await tester.tap(find.byKey(const ValueKey('tab-study')));
    await tester.pumpAndSettle();
    expect(cards(), 6);
    expect(find.descendant(of: button, matching: find.text('See all')), findsOneWidget);

    await press(tester);
    expect(cards(), 9);
    expect(find.descendant(of: button, matching: find.text('Show less')), findsOneWidget);
    expect(find.descendant(of: button, matching: find.byIcon(Icons.expand_less)), findsOneWidget);

    for (var round = 0; round < 3; round++) {
      await press(tester);
      expect(cards(), 0, reason: 'folded: no cards');
      expect(find.text('My Signs'), findsNothing);
      expect(find.text('Categories'), findsOneWidget, reason: 'the title stays');
      expect(find.descendant(of: button, matching: find.text('Show categories')), findsOneWidget);
      expect(find.descendant(of: button, matching: find.byIcon(Icons.expand_more)), findsOneWidget);

      await press(tester);
      expect(cards(), 9, reason: 'unfolded: all of them');
      expect(find.descendant(of: button, matching: find.text('Show less')), findsOneWidget);
    }

    // Into a category's page and back: the list as it was left.
    await press(tester);
    await press(tester);
    expect(cards(), 9);
    await tester.tap(find.byKey(const ValueKey('category-card-spots')));
    await tester.pumpAndSettle();
    expect(find.byType(DeckPage), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(cards(), 9, reason: 'as it was left');
    await press(tester);
    expect(cards(), 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('with only a few categories the button folds and unfolds them', (tester) async {
    await pumpApp(tester, decks: decks.take(3).toList());
    await tester.tap(find.byKey(const ValueKey('tab-study')));
    await tester.pumpAndSettle();
    expect(cards(), 3);
    expect(find.descendant(of: button, matching: find.text('Show less')), findsOneWidget);
    await press(tester);
    expect(cards(), 0);
    await press(tester);
    expect(cards(), 3);
  });
}
