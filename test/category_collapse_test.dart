import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/models/deck.dart';
import 'package:sign_swipe/models/sign_card.dart';
import 'package:sign_swipe/ui/screens/deck_page.dart';
import 'package:sign_swipe/ui/screens/session_screen.dart';

import 'support/pump_app.dart';

/// The categories' fold: folded at first into the quick study card (never
/// both, never neither), with the real totals; its tiles start a category's
/// study without unfolding, 더보기 offers every category, and only the arrow
/// unfolds and folds, as often as pressed.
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
    testWidgets('folded at first, then unfold and fold, again and again, at ${width.toInt()} wide', (tester) async {
      await pumpApp(tester, decks: decks, size: Size(width, 4000), prefs: {'progress.v1': jsonEncode(studied)});
      await openCollection(tester, unfold: false);

      for (var round = 0; round < 3; round++) {
        // 1. Folded: the quick study card instead of the cards.
        expect(cards(), 0);
        expect(find.text('My Signs'), findsNothing);
        expect(summary, findsOneWidget);
        expect(find.byTooltip('Show categories'), findsOneWidget);
        expect(find.descendant(of: button, matching: find.byIcon(Icons.expand_more)), findsOneWidget);
        // Four categories as tiles, then the rest behind 더보기.
        for (final id in ['spots', 'food', 'menu', 'transit']) {
          expect(find.byKey(ValueKey('quick-$id')), findsOneWidget);
        }
        expect(find.byKey(const ValueKey('quick-notices')), findsNothing);
        expect(find.descendant(of: find.byKey(const ValueKey('quick-more')), matching: find.text('+5')), findsOneWidget);
        // Its totals are the real ones: 2 of 9 signs, 22%.
        final share = tester.widget<RichText>(find.descendant(of: find.byKey(const ValueKey('quick-share')), matching: find.byType(RichText)));
        expect(share.text.toPlainText(), allOf(contains('Collected overall'), contains('22%'), contains('2 / 9 signs')));

        // 2. Unfolded: the cards again, no quick study card.
        await press(tester);
        expect(cards(), 9);
        expect(summary, findsNothing);
        expect(find.byTooltip('Show less'), findsOneWidget);
        await press(tester);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a category tile starts its study at once, without unfolding', (tester) async {
    await pumpApp(tester, decks: decks, size: const Size(420, 4000));
    await openCollection(tester, unfold: false);
    await tester.tap(find.byKey(const ValueKey('quick-food')));
    await tester.pumpAndSettle();
    expect(sessionSigns(tester), ['food-1']);
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();
    expect(cards(), 0, reason: 'still folded');
    expect(summary, findsOneWidget);
  });

  testWidgets('더보기 offers every category; one starts its study', (tester) async {
    await pumpApp(tester, decks: decks, size: const Size(420, 4000));
    await openCollection(tester, unfold: false);
    await tester.tap(find.byKey(const ValueKey('quick-more')));
    await tester.pumpAndSettle();
    expect(find.text('Choose a category'), findsOneWidget);
    for (final id in ids) {
      expect(find.byKey(ValueKey('quick-all-$id')), findsOneWidget);
    }
    expect(find.byType(SessionScreen), findsNothing);
    await tester.tap(find.byKey(const ValueKey('quick-all-medical')));
    await tester.pumpAndSettle();
    expect(find.text('Choose a category'), findsNothing, reason: 'the sheet closes');
    expect(sessionSigns(tester), ['medical-1']);
  });

  testWidgets('unfolded, a category still opens its page; the fold holds across it', (tester) async {
    await pumpApp(tester, decks: decks, size: const Size(420, 4000));
    await openCollection(tester, unfold: false);
    await press(tester);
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
