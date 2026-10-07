import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/data/content_repository.dart';
import 'package:sign_swipe/domain/romanizer.dart';
import 'package:sign_swipe/models/deck.dart';

/// Validates the bundled official content (NFR-REL-02 automated part).
void main() {
  late List<Deck> decks;

  setUpAll(() {
    decks = ContentRepository.parseDecks(File(ContentRepository.assetPath).readAsStringSync());
  });

  test('ships at least five decks with cards', () {
    expect(decks.length, greaterThanOrEqualTo(5));
    for (final d in decks) {
      expect(d.cards, isNotEmpty, reason: d.id);
      expect(d.title['en'], isNotEmpty, reason: d.id);
      expect(d.level, inInclusiveRange(1, 3));
    }
  });

  test('deck and card ids are unique', () {
    final deckIds = decks.map((d) => d.id).toList();
    expect(deckIds.toSet().length, deckIds.length);
    final cardIds = [for (final d in decks) ...d.cards.map((c) => c.id)];
    expect(cardIds.toSet().length, cardIds.length);
  });

  test('every card has an English meaning and a valid level', () {
    for (final c in decks.expand((d) => d.cards)) {
      expect(c.meaning['en'], isNotEmpty, reason: c.id);
      expect(c.level, inInclusiveRange(1, 3), reason: c.id);
      expect(c.tip == null || c.tip!['en']!.isNotEmpty, isTrue, reason: c.id);
    }
  });

  test('reviewed romanization agrees with the Revised Romanization rules', () {
    const r = Romanizer();
    for (final c in decks.expand((d) => d.cards)) {
      expect(c.romanization, r.romanize(c.textKo), reason: '${c.id} ${c.textKo}');
    }
  });

  test('breakdown parts spell out the sign text', () {
    for (final c in decks.expand((d) => d.cards)) {
      expect(c.breakdown, isNotEmpty, reason: c.id);
      expect(c.breakdown.map((m) => m.ko).join(), c.textKo.replaceAll(' ', ''), reason: c.id);
      for (final m in c.breakdown) {
        expect(m.gloss['en'], isNotEmpty, reason: '${c.id} ${m.ko}');
      }
    }
  });
}
