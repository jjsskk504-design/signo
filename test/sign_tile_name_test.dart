import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/models/deck.dart';
import 'package:sign_swipe/models/sign_card.dart';
import 'package:sign_swipe/ui/screens/deck_page.dart';

import 'support/pump_app.dart';

/// In a category's list the Korean name, the thing to read, is never cut
/// short (QA H-3: "대사관 앞 환전" showed as "대사…").
void main() {
  const names = ['대사관 앞 환전', '돌솥비빔밥', '마약김밥', '관계자 외 출입금지'];
  final deck = Deck(
    id: 'spots',
    title: const {'en': 'Popular Spots'},
    category: 'spots',
    level: 1,
    icon: '📍',
    cards: [
      for (final (i, n) in names.indexed)
        SignCard(id: 's$i', deckId: 'spots', textKo: n, romanization: 'daesagwan ap hwanjeon', meaning: const {'en': 'Money exchange in front of the embassy (Myeongdong)'}),
    ],
  );

  testWidgets('long Korean names show whole on a phone-sized screen', (tester) async {
    await pumpApp(tester, decks: [deck], size: const Size(390, 1400));
    tester.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute<void>(builder: (_) => const DeckPage(deckId: 'spots')));
    await tester.pumpAndSettle();
    for (final n in names) {
      final text = tester.renderObject<RenderParagraph>(find.text(n).last); // after the small signboard
      expect(text.didExceedMaxLines, isFalse, reason: '$n is cut short');
    }
    expect(find.text('New'), findsNWidgets(names.length), reason: 'the status stays on each row');
  });
}
