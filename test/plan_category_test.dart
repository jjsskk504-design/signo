import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/models/deck.dart';
import 'package:sign_swipe/models/sign_card.dart';
import 'package:sign_swipe/state/providers.dart';
import 'package:sign_swipe/state/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'support/pump_app.dart';

/// Today's plan by category: one choice instead of picking signs one by
/// one; the signs of the chosen category are picked for the learner and
/// only shown, and the study goes through just those.
void main() {
  Deck deck(String id, List<String> words) => Deck(id: id, title: {'en': 'Deck $id'}, category: id, level: 1, icon: '', cards: [
        for (final w in words) SignCard(id: '$id-$w', deckId: id, textKo: w, romanization: w, meaning: {'en': w}),
      ]);
  final decks = [deck('food', ['김밥', '커피']), deck('transit', ['지하철', '버스', '택시'])];

  testWidgets('choosing a category shows its signs and studies only them', (tester) async {
    await pumpApp(tester, decks: decks);
    await tester.tap(find.text('Start swiping'));
    await tester.pumpAndSettle();
    final signs = find.byKey(const ValueKey('plan-signs'));
    String shown() => (tester.widgetList<Text>(find.descendant(of: signs, matching: find.byType(Text))).last).data!;

    // All categories at first.
    expect(find.byKey(const ValueKey('plan-category-all')), findsOneWidget);
    expect(shown(), allOf(contains('김밥'), contains('지하철')));
    expect(find.byType(FilterChip), findsNothing, reason: 'no sign to pick one by one');

    // Transit only.
    final transit = find.byKey(const ValueKey('plan-category-transit'));
    await tester.ensureVisible(transit);
    await tester.pumpAndSettle();
    await tester.tap(transit);
    await tester.pumpAndSettle();
    expect(shown(), allOf(contains('지하철'), contains('버스'), contains('택시')));
    expect(shown(), isNot(contains('김밥')));
    expect(find.text('Signs to study (3)'), findsOneWidget);

    final start = find.byKey(const ValueKey('plan-start'));
    await tester.ensureVisible(start);
    await tester.tap(start);
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
    expect({for (final c in container.read(sessionProvider)!.queue) c.deckId}, {'transit'});
    expect(container.read(allCardsProvider), hasLength(5));
  });
}
