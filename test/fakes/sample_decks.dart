import 'package:sign_swipe/models/deck.dart';
import 'package:sign_swipe/models/sign_card.dart';

/// A tiny catalog for widget tests: one deck, two cards, no photos, so the
/// app settles without loading the bundled content.
final sampleDecks = [
  const Deck(
    id: 'food',
    title: {'en': 'Food & Cafés'},
    category: 'food',
    level: 1,
    icon: '🍜',
    cards: [
      SignCard(
        id: 'k1',
        deckId: 'food',
        textKo: '김밥',
        romanization: 'gimbap',
        meaning: {'en': 'Seaweed rice roll'},
        breakdown: [
          Morpheme(ko: '김', roman: 'gim', gloss: {'en': 'seaweed'}),
          Morpheme(ko: '밥', roman: 'bap', gloss: {'en': 'rice'}),
        ],
      ),
      SignCard(id: 'k2', deckId: 'food', textKo: '커피', romanization: 'keopi', meaning: {'en': 'Coffee'}),
    ],
  ),
];
