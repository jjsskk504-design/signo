import 'dart:math';

import '../models/card_progress.dart';
import '../models/sign_card.dart';

/// Builds the card queue for one study session (PRD §7.4 "세션 구성").
///
/// 1. Due review cards first, oldest due date first.
/// 2. Then new cards, up to [newLimit]: those listed in [first] (the
///    learner's newest photographed signs) in that order, then the others,
///    easiest level first. With a [seed]
///    each card gets its own place for that seed, so studying one card
///    leaves the others in the same order; otherwise they are shuffled.
/// 3. Shuffle lightly so no deck appears more than twice in a row.
class SessionBuilder {
  const SessionBuilder();

  static const maxSameDeckRun = 2;

  List<SignCard> build({
    required List<SignCard> cards,
    required Map<String, CardProgress> progress,
    required DateTime now,
    required int sessionSize,
    required int newLimit,
    Random? random,
    int? seed,
    List<String> first = const [],
  }) {

    final due = cards.where((c) => progress[c.id]?.isDue(now) ?? false).toList()
      ..sort((a, b) => progress[a.id]!.dueAt!.compareTo(progress[b.id]!.dueAt!));

    final fresh = cards.where((c) => progress[c.id]?.isNew ?? true).toList();
    if (seed != null) {
      fresh.sort((a, b) => hash(a.id, seed).compareTo(hash(b.id, seed)));
    } else {
      fresh.shuffle(random ?? Random());
    }
    // Stable sort after that: the same order within a level.
    _stableSortBy(fresh, (c) => c.level);
    if (first.isNotEmpty) {
      final rank = {for (var i = 0; i < first.length; i++) first[i]: i};
      _stableSortBy(fresh, (c) => rank[c.id] ?? first.length);
    }

    final picked = <SignCard>[
      ...due.take(sessionSize),
    ];
    final room = sessionSize - picked.length;
    if (room > 0 && newLimit > 0) {
      picked.addAll(fresh.take(min(room, newLimit)));
    }
    return _spreadDecks(picked);
  }

  /// Greedy reorder that avoids runs longer than [maxSameDeckRun] from one
  /// deck while keeping the original priority as much as possible.
  List<SignCard> _spreadDecks(List<SignCard> cards) {
    final pending = [...cards];
    final out = <SignCard>[];
    while (pending.isNotEmpty) {
      var idx = 0;
      if (_runLength(out) >= maxSameDeckRun) {
        final last = out.last.deckId;
        final alt = pending.indexWhere((c) => c.deckId != last);
        if (alt >= 0) idx = alt;
      }
      out.add(pending.removeAt(idx));
    }
    return out;
  }

  int _runLength(List<SignCard> out) {
    if (out.isEmpty) return 0;
    var n = 0;
    for (var i = out.length - 1; i >= 0 && out[i].deckId == out.last.deckId; i--) {
      n++;
    }
    return n;
  }

  /// 32-bit FNV-1a of [text] from [seed]. The multiply is split in halves
  /// so it stays exact on the web too (JavaScript numbers lose bits past
  /// 2^53), giving the same order in the browser and on phones.
  static int hash(String text, [int seed = 0]) {
    var h = (0x811c9dc5 ^ seed) & 0xffffffff;
    for (final c in text.codeUnits) {
      h = _mul32((h ^ c) & 0xffffffff, 0x01000193);
    }
    return h;
  }

  static int _mul32(int a, int b) => (((a & 0xffff) * b) + ((((a >> 16) * b) & 0xffff) << 16)) & 0xffffffff;

  static void _stableSortBy<T>(List<T> list, int Function(T) key) {
    final indexed = list.asMap().entries.toList()
      ..sort((a, b) {
        final c = key(a.value).compareTo(key(b.value));
        return c != 0 ? c : a.key.compareTo(b.key);
      });
    list
      ..clear()
      ..addAll(indexed.map((e) => e.value));
  }
}
