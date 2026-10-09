import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/session_builder.dart';
import '../models/sign_card.dart';
import 'providers.dart';

/// One answered card in the current session.
class SwipeResult {
  const SwipeResult({required this.card, required this.known, required this.flipped});

  final SignCard card;
  final bool known;
  final bool flipped;
}

class SwipeHistoryEntry {
  const SwipeHistoryEntry(this.result, this.undo, this.requeued);

  final SwipeResult result;
  final ReviewUndo undo;

  /// Whether this swipe appended the card to the end of the queue.
  final bool requeued;
}

class SessionState {
  const SessionState({
    required this.queue,
    required this.results,
    required this.plannedCount,
    required this.requeuedIds,
    this.history = const [],
  });

  /// Remaining cards; `queue.first` is the card on top of the stack.
  final List<SignCard> queue;
  final List<SwipeResult> results;

  /// Distinct cards selected when the session started.
  final int plannedCount;

  /// Cards already sent back once this session (FR-SWP-10: only once).
  final Set<String> requeuedIds;
  final List<SwipeHistoryEntry> history;

  SignCard? get current => queue.firstOrNull;
  bool get isFinished => queue.isEmpty;
  bool get canUndo => history.isNotEmpty;

  /// First answer per card decides the session score.
  Iterable<SwipeResult> get firstAnswers {
    final seen = <String>{};
    return results.where((r) => seen.add(r.card.id));
  }

  int get knownCount => firstAnswers.where((r) => r.known).length;
  int get unknownCount => firstAnswers.where((r) => !r.known).length;
  List<SignCard> get missedCards => [for (final r in firstAnswers) if (!r.known) r.card];
}

final sessionProvider = NotifierProvider<SessionController, SessionState?>(SessionController.new);

class SessionController extends Notifier<SessionState?> {
  /// FR-SWP-07: how far back "Again" (and undo) can go: the whole session.
  static const maxUndo = 500;

  @override
  SessionState? build() => null;

  /// Starts a session over [deckIds], or every deck when null.
  /// Returns false when there is nothing to study right now.
  bool start({Set<String>? deckIds}) {
    final settings = ref.read(settingsProvider);
    final progressNotifier = ref.read(progressProvider.notifier);
    final today = progressNotifier.todayCounts();
    final progress = ref.read(progressProvider);
    final cards = ref.read(allCardsProvider).where((c) => deckIds == null || deckIds.contains(c.deckId)).toList();

    final queue = const SessionBuilder().build(
      cards: cards,
      progress: progress.cards,
      now: ref.read(clockProvider)(),
      sessionSize: settings.sessionSize,
      newLimit: (settings.dailyNewLimit - today.newCards).clamp(0, settings.dailyNewLimit),
    );
    if (queue.isEmpty) {
      state = null;
      return false;
    }
    state = SessionState(queue: queue, results: const [], plannedCount: queue.length, requeuedIds: const {});
    return true;
  }

  /// Starts an extra session with new cards, ignoring today's new-card limit
  /// ("더 학습하기" on the done screen).
  bool startExtra({Set<String>? deckIds}) {
    final settings = ref.read(settingsProvider);
    final progress = ref.read(progressProvider);
    final cards = ref.read(allCardsProvider).where((c) => deckIds == null || deckIds.contains(c.deckId)).toList();
    final queue = const SessionBuilder().build(
      cards: cards,
      progress: progress.cards,
      now: ref.read(clockProvider)(),
      sessionSize: settings.sessionSize,
      newLimit: settings.sessionSize,
    );
    if (queue.isEmpty) return false;
    state = SessionState(queue: queue, results: const [], plannedCount: queue.length, requeuedIds: const {});
    return true;
  }

  void answer({required bool known, required bool flipped}) {
    final s = state;
    final card = s?.current;
    if (s == null || card == null) return;

    final undo = ref.read(progressProvider.notifier).record(card, known: known, flipped: flipped);
    final requeue = !known && !s.requeuedIds.contains(card.id);
    final result = SwipeResult(card: card, known: known, flipped: flipped);

    final history = [...s.history, SwipeHistoryEntry(result, undo, requeue)];
    state = SessionState(
      queue: [...s.queue.skip(1), if (requeue) card],
      results: [...s.results, result],
      plannedCount: s.plannedCount,
      requeuedIds: requeue ? {...s.requeuedIds, card.id} : s.requeuedIds,
      history: history.length > maxUndo ? history.sublist(history.length - maxUndo) : history,
    );
  }

  /// Restores the last swiped card to the top of the stack.
  SwipeResult? undo() {
    final s = state;
    if (s == null || s.history.isEmpty) return null;
    final last = s.history.last;
    ref.read(progressProvider.notifier).undo(last.undo);

    final queue = [...s.queue];
    if (last.requeued) queue.removeLast();
    state = SessionState(
      queue: [last.result.card, ...queue],
      results: s.results.sublist(0, s.results.length - 1),
      plannedCount: s.plannedCount,
      requeuedIds: last.requeued ? ({...s.requeuedIds}..remove(last.result.card.id)) : s.requeuedIds,
      history: s.history.sublist(0, s.history.length - 1),
    );
    return last.result;
  }

  void end() => state = null;
}
