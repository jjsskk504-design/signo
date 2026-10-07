import 'dart:math';

import '../models/card_progress.dart';
import '../models/sign_card.dart';

/// Builds the card queue for one study session (PRD §7.4 "세션 구성").
///
/// 1. Due review cards first, oldest due date first.
/// 2. Then new cards, easiest level first, up to [newLimit].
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
  }) {
    final rng = random ?? Random();

    final due = cards.where((c) => progress[c.id]?.isDue(now) ?? false).toList()
      ..sort((a, b) => progress[a.id]!.dueAt!.compareTo(progress[b.id]!.dueAt!));

    final fresh = cards.where((c) => progress[c.id]?.isNew ?? true).toList()..shuffle(rng);
    // Stable sort after shuffle: random order within the same level.
    _stableSortBy(fresh, (c) => c.level);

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
