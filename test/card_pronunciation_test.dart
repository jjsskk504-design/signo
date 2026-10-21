import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/models/deck.dart';
import 'package:sign_swipe/models/sign_card.dart';

import 'support/pump_app.dart';

/// The sign page shows how the word is said, not its spelling cut into
/// syllables (QA H-2): 맛집 [맏찝], and a card's own pronunciation where
/// no rule can tell (비빔밥 [비빔빱]).
void main() {
  Deck deckOf(SignCard card) => Deck(id: 'food', title: const {'en': 'Food & Cafés'}, category: 'food', level: 1, icon: '🍜', cards: [card]);

  Future<void> openTodaysSign(WidgetTester tester, SignCard card) async {
    await pumpApp(tester, decks: [deckOf(card)]);
    await tester.tap(find.byTooltip('Show menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('See this sign'));
    await tester.pumpAndSettle();
  }

  testWidgets('맛집 is shown as [맏찝]', (tester) async {
    await openTodaysSign(tester, const SignCard(id: 'food-matjip', deckId: 'food', textKo: '맛집', romanization: 'matjip', meaning: {'en': 'x'}));
    expect(find.text('[맏찝]'), findsOneWidget);
    expect(find.text('[맛·집]'), findsNothing);
  });

  testWidgets("a card's own pronunciation wins", (tester) async {
    await openTodaysSign(
      tester,
      const SignCard(id: 'food-bibimbap', deckId: 'food', textKo: '비빔밥', romanization: 'bibimbap', meaning: {'en': 'x'}, pronunciation: '비빔빱'),
    );
    expect(find.text('[비빔빱]'), findsOneWidget);
  });

  test('pronunciation is read from the content', () {
    final card = SignCard.fromJson({'id': 'a', 'textKo': '치과', 'romanization': 'chigwa', 'meaning': {'en': 'x'}, 'pronunciation': '치꽈'}, 'd');
    expect(card.pronunciation, '치꽈');
    expect(SignCard.fromJson({'id': 'a', 'textKo': '역', 'romanization': 'yeok', 'meaning': {'en': 'x'}}, 'd').pronunciation, isNull);
  });
}
