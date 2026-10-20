import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/progress_repository.dart';
import '../domain/session_builder.dart';
import '../models/settings.dart';
import '../models/sign_card.dart';
import 'providers.dart';

/// A seed that stays the same all day: new signs keep one order through
/// the day, so the sign home shows as next is the one a session starts
/// with, and studying a few doesn't reorder the rest.
int daySeed(DateTime now) => SessionBuilder.hash(dayKey(now));

/// The queue a session started now would study. [extra] ignores today's
/// new-sign limit ("Learn more signs").
List<SignCard> plannedQueue({
  required List<SignCard> cards,
  required ProgressState progress,
  required AppSettings settings,
  required DateTime now,
  bool extra = false,
}) {
  final day = dayKey(now);
  final newToday = progress.today.day == day ? progress.today.newCards : 0;
  return const SessionBuilder().build(
    cards: cards,
    progress: progress.cards,
    now: now,
    sessionSize: settings.sessionSize,
    newLimit: extra ? settings.sessionSize : (settings.dailyNewLimit - newToday).clamp(0, settings.dailyNewLimit),
    seed: daySeed(now),
  );
}

/// The sign to read next: the first of today's session, or of an extra one
/// once today's study is done. Null when there is nothing left to study.
final nextCardProvider = Provider<SignCard?>((ref) {
  final cards = ref.watch(allCardsProvider);
  final progress = ref.watch(progressProvider);
  final settings = ref.watch(settingsProvider);
  final now = ref.watch(clockProvider)();
  List<SignCard> plan({bool extra = false}) =>
      plannedQueue(cards: cards, progress: progress, settings: settings, now: now, extra: extra);
  return plan().firstOrNull ?? plan(extra: true).firstOrNull;
});

/// The studied sign due for review soonest, for the home card when every
/// sign has been studied and nothing is due yet. Null before any study.
final upcomingCardProvider = Provider<SignCard?>((ref) {
  final cards = ref.watch(allCardsProvider);
  final progress = ref.watch(progressProvider);
  SignCard? soonest;
  DateTime? at;
  for (final c in cards) {
    final due = progress.of(c.id).dueAt;
    if (due != null && (at == null || due.isBefore(at))) {
      soonest = c;
      at = due;
    }
  }
  return soonest;
});

/// One answered card in the current session.
class SwipeResult {
  const SwipeResult({required this.card, required this.known, required this.flipped});

  final SignCard card;
  final bool known;
  final bool flipped;
}

/// An answer that changed the study record, kept so it can be taken back
/// (Z, FR-SWP-07).
class SwipeHistoryEntry {
  const SwipeHistoryEntry(this.result, this.undo, this.requeued, {required this.index, required this.memorized});

  final SwipeResult result;
  final ReviewUndo undo;

  /// Whether this answer added the card again at the end of the session.
  final bool requeued;

  /// Where the card stood in [SessionState.cards] when it was answered.
  final int index;

  /// Whether this answer memorized the card for the first time.
  final bool memorized;
}

/// A session: the cards in order and where the learner is ([index]), kept
/// apart from what has been memorized ([memorizedIds]). Moving back and
/// forth changes only the position; the memorized set only grows, once per
/// card, when a card is memorized for the first time.
class SessionState {
  const SessionState({
    required this.cards,
    required this.results,
    required this.plannedCount,
    required this.requeuedIds,
    this.index = 0,
    this.memorizedIds = const {},
    this.history = const [],
    this.reviewIds = const {},
  });

  /// Every card of the session in order, a missed card once more at the end.
  final List<SignCard> cards;

  /// The position of the card on top of the stack.
  final int index;

  /// Cards memorized this session, by id, each once.
  final Set<String> memorizedIds;

  /// Answers that changed the study record, in order.
  final List<SwipeResult> results;

  /// Distinct cards selected when the session started.
  final int plannedCount;

  /// Cards already sent back once this session (FR-SWP-10: only once).
  final Set<String> requeuedIds;
  final List<SwipeHistoryEntry> history;

  /// Cards the learner went back to look at again ("다시 보기"), by card id:
  /// each counts once however often it is looked at again.
  final Set<String> reviewIds;

  /// The card on top, then the cards still to memorize after it, in the
  /// order moving on shows them (memorized ones are skipped).
  List<SignCard> get queue => index >= cards.length
      ? const []
      : [cards[index], for (final c in cards.skip(index + 1)) if (!memorizedIds.contains(c.id)) c];
  SignCard? get current => index < cards.length ? cards[index] : null;

  /// The card a step back, which a left swipe or 다시 보기 brings back.
  SignCard? get previous => index > 0 && index <= cards.length ? cards[index - 1] : null;
  bool get isFinished => index >= cards.length;
  bool get canGoBack => index > 0;
  bool get canUndo => history.isNotEmpty;

  /// Distinct cards to memorize this session.
  int get total => {for (final c in cards) c.id}.length;
  int get memorizedCount => memorizedIds.length;

  /// Share of the session's cards memorized, 0–1.
  double get progress => total == 0 ? 0 : memorizedCount / total;

  /// First answer per card decides the session score.
  Iterable<SwipeResult> get firstAnswers {
    final seen = <String>{};
    return results.where((r) => seen.add(r.card.id));
  }

  int get knownCount => firstAnswers.where((r) => r.known).length;
  int get unknownCount => firstAnswers.where((r) => !r.known).length;
  List<SignCard> get missedCards => [for (final r in firstAnswers) if (!r.known) r.card];

  SessionState copyWith({
    List<SignCard>? cards,
    int? index,
    Set<String>? memorizedIds,
    List<SwipeResult>? results,
    Set<String>? requeuedIds,
    List<SwipeHistoryEntry>? history,
    Set<String>? reviewIds,
  }) =>
      SessionState(
        cards: cards ?? this.cards,
        index: index ?? this.index,
        memorizedIds: memorizedIds ?? this.memorizedIds,
        results: results ?? this.results,
        plannedCount: plannedCount,
        requeuedIds: requeuedIds ?? this.requeuedIds,
        history: history ?? this.history,
        reviewIds: reviewIds ?? this.reviewIds,
      );
}

final sessionProvider = NotifierProvider<SessionController, SessionState?>(SessionController.new);

class SessionController extends Notifier<SessionState?> {
  /// FR-SWP-07: how far back undo can go: the whole session.
  static const maxUndo = 500;

  @override
  SessionState? build() => null;

  SessionState _begin(List<SignCard> queue) =>
      SessionState(cards: queue, results: const [], plannedCount: queue.length, requeuedIds: const {});

  /// Starts a session over [deckIds], or every deck when null.
  /// Returns false when there is nothing to study right now.
  bool start({Set<String>? deckIds}) {
    ref.read(progressProvider.notifier).todayCounts(); // rolls the day over
    final queue = plannedQueue(
      cards: ref.read(allCardsProvider).where((c) => deckIds == null || deckIds.contains(c.deckId)).toList(),
      progress: ref.read(progressProvider),
      settings: ref.read(settingsProvider),
      now: ref.read(clockProvider)(),
    );
    if (queue.isEmpty) {
      state = null;
      return false;
    }
    state = _begin(queue);
    return true;
  }

  /// Starts a session over exactly [cards], in this order ("Study this word"
  /// on a sign's own page).
  bool startWith(List<SignCard> cards) {
    if (cards.isEmpty) return false;
    ref.read(progressProvider.notifier).todayCounts(); // rolls the day over
    state = _begin([...cards]);
    return true;
  }

  /// Starts an extra session with new cards, ignoring today's new-card limit
  /// ("더 학습하기" on the done screen).
  bool startExtra({Set<String>? deckIds}) {
    final queue = plannedQueue(
      cards: ref.read(allCardsProvider).where((c) => deckIds == null || deckIds.contains(c.deckId)).toList(),
      progress: ref.read(progressProvider),
      settings: ref.read(settingsProvider),
      now: ref.read(clockProvider)(),
      extra: true,
    );
    if (queue.isEmpty) return false;
    state = _begin(queue);
    return true;
  }

  /// The position after [from]: the next card not memorized yet. Cards
  /// memorized already (seen again after going back, or a missed card's
  /// second appearance) are skipped, not shown again.
  static int _forward(List<SignCard> cards, int from, Set<String> memorized) {
    var i = from + 1;
    while (i < cards.length && memorized.contains(cards[i].id)) {
      i++;
    }
    return i;
  }

  /// Answers the card on top and moves on. Know it (a right swipe or the
  /// button) memorizes a card the first time only; a card already memorized
  /// just moves on, recorded and counted once. A miss sends a card that is
  /// not memorized to the end once (FR-SWP-10) and never lowers the count.
  void answer({required bool known, required bool flipped}) {
    final s = state;
    final card = s?.current;
    if (s == null || card == null) return;

    if (s.memorizedIds.contains(card.id)) {
      state = s.copyWith(index: _forward(s.cards, s.index, s.memorizedIds));
      return;
    }

    final undo = ref.read(progressProvider.notifier).record(card, known: known, flipped: flipped);
    final requeue = !known && !s.requeuedIds.contains(card.id);
    final result = SwipeResult(card: card, known: known, flipped: flipped);
    final memorized = known ? {...s.memorizedIds, card.id} : s.memorizedIds;
    final cards = [...s.cards, if (requeue) card];
    final history = [...s.history, SwipeHistoryEntry(result, undo, requeue, index: s.index, memorized: known)];
    state = s.copyWith(
      cards: cards,
      index: _forward(cards, s.index, memorized),
      memorizedIds: memorized,
      results: [...s.results, result],
      requeuedIds: requeue ? {...s.requeuedIds, card.id} : s.requeuedIds,
      history: history.length > maxUndo ? history.sublist(history.length - maxUndo) : history,
    );
  }

  /// Takes the last recorded answer back (Z) and returns to that card.
  SwipeResult? undo() {
    final s = state;
    if (s == null || s.history.isEmpty) return null;
    final last = s.history.last;
    ref.read(progressProvider.notifier).undo(last.undo);

    final cards = [...s.cards];
    if (last.requeued) cards.removeLast();
    state = s.copyWith(
      cards: cards,
      index: last.index,
      memorizedIds: last.memorized ? ({...s.memorizedIds}..remove(last.result.card.id)) : s.memorizedIds,
      results: s.results.sublist(0, s.results.length - 1),
      requeuedIds: last.requeued ? ({...s.requeuedIds}..remove(last.result.card.id)) : s.requeuedIds,
      history: s.history.sublist(0, s.history.length - 1),
    );
    return last.result;
  }

  /// "다시 보기" (a left swipe or the button): back to the card a step
  /// before, to look at it again. Only the position moves: nothing that was
  /// memorized or recorded is taken back. The card is marked as looked at
  /// again, once per card. Null on the first card.
  SignCard? goBack() {
    final s = state;
    final card = s?.previous;
    if (s == null || card == null) return null;
    state = s.copyWith(index: s.index - 1, reviewIds: {...s.reviewIds, card.id});
    return card;
  }

  void end() => state = null;
}
