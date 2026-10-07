import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/content_repository.dart';
import '../data/progress_repository.dart';
import '../domain/leitner_scheduler.dart';
import '../models/card_progress.dart';
import '../models/deck.dart';
import '../models/settings.dart';
import '../models/sign_card.dart';
import '../models/sign_photo.dart';

/// Overridden in `main()` with the loaded instance.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('sharedPreferencesProvider must be overridden'),
);

/// Injectable clock so tests can control time.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final progressRepositoryProvider =
    Provider<ProgressRepository>((ref) => ProgressRepository(ref.watch(sharedPreferencesProvider)));

final contentRepositoryProvider = Provider<ContentRepository>((ref) => ContentRepository());

final decksProvider = FutureProvider<List<Deck>>((ref) => ref.watch(contentRepositoryProvider).loadDecks());

final photosProvider = FutureProvider<Map<String, SignPhoto>>((ref) => ref.watch(contentRepositoryProvider).loadPhotos());

/// The bundled photo with this key, once loaded.
final photoProvider = Provider.family<SignPhoto?, String>((ref, key) => ref.watch(photosProvider).valueOrNull?[key]);

final allCardsProvider = Provider<List<SignCard>>((ref) {
  final decks = ref.watch(decksProvider).valueOrNull ?? const <Deck>[];
  return [for (final d in decks) ...d.cards];
});

// ---------------------------------------------------------------------------
// Settings

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);

class SettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() => ref.watch(progressRepositoryProvider).loadSettings();

  void update(AppSettings Function(AppSettings) change) {
    state = change(state);
    ref.read(progressRepositoryProvider).saveSettings(state);
  }
}

// ---------------------------------------------------------------------------
// Progress

class ProgressState {
  const ProgressState({required this.cards, required this.studyDays, required this.today});

  final Map<String, CardProgress> cards;
  final Set<String> studyDays;
  final DailyCounts today;

  CardProgress of(String cardId) => cards[cardId] ?? CardProgress(cardId: cardId);

  ProgressState copyWith({Map<String, CardProgress>? cards, Set<String>? studyDays, DailyCounts? today}) =>
      ProgressState(
        cards: cards ?? this.cards,
        studyDays: studyDays ?? this.studyDays,
        today: today ?? this.today,
      );
}

/// What [ProgressNotifier.record] changed, so the swipe can be undone.
class ReviewUndo {
  const ReviewUndo(this.before);
  final ProgressState before;
}

final progressProvider = NotifierProvider<ProgressNotifier, ProgressState>(ProgressNotifier.new);

class ProgressNotifier extends Notifier<ProgressState> {
  static const _scheduler = LeitnerScheduler();

  ProgressRepository get _repo => ref.read(progressRepositoryProvider);
  DateTime _now() => ref.read(clockProvider)();

  @override
  ProgressState build() {
    final repo = ref.watch(progressRepositoryProvider);
    return ProgressState(
      cards: repo.loadProgress(),
      studyDays: repo.loadStudyDays(),
      today: repo.loadDailyCounts(dayKey(_now())),
    );
  }

  /// Refreshes the daily counters when the date has changed since build.
  DailyCounts todayCounts() {
    final day = dayKey(_now());
    if (state.today.day != day) state = state.copyWith(today: DailyCounts(day));
    return state.today;
  }

  ReviewUndo record(SignCard card, {required bool known, required bool flipped}) {
    final now = _now();
    final before = state.copyWith(today: todayCounts());
    final p = before.of(card.id);
    final next = known ? _scheduler.onKnown(p, flipped: flipped, now: now) : _scheduler.onUnknown(p, now: now);

    _set(before.copyWith(
      cards: {...before.cards, card.id: next},
      studyDays: {...before.studyDays, dayKey(now)},
      today: before.today.copyWith(
        newCards: before.today.newCards + (p.isNew ? 1 : 0),
        reviews: before.today.reviews + 1,
      ),
    ));
    return ReviewUndo(before);
  }

  void undo(ReviewUndo token) => _set(token.before);

  Future<void> resetAll() async {
    await _repo.clearAll();
    state = ProgressState(cards: const {}, studyDays: const {}, today: DailyCounts(dayKey(_now())));
  }

  void _set(ProgressState s) {
    state = s;
    _repo
      ..saveProgress(s.cards)
      ..saveStudyDays(s.studyDays)
      ..saveDailyCounts(s.today);
  }
}

// ---------------------------------------------------------------------------
// Derived stats for the home screen (FR-PRG-01)

class HomeStats {
  const HomeStats({
    required this.dueCount,
    required this.reviewsToday,
    required this.newRemainingToday,
    required this.streak,
    required this.studiedToday,
  });

  final int dueCount;
  final int reviewsToday;
  final int newRemainingToday;
  final int streak;
  final bool studiedToday;
}

final homeStatsProvider = Provider<HomeStats>((ref) {
  final progress = ref.watch(progressProvider);
  final settings = ref.watch(settingsProvider);
  final cards = ref.watch(allCardsProvider);
  final now = ref.watch(clockProvider)();
  final today = progress.today.day == dayKey(now) ? progress.today : DailyCounts(dayKey(now));
  final unseen = cards.where((c) => progress.of(c.id).isNew).length;
  final allowance = (settings.dailyNewLimit - today.newCards).clamp(0, settings.dailyNewLimit);
  return HomeStats(
    dueCount: cards.where((c) => progress.of(c.id).isDue(now)).length,
    reviewsToday: today.reviews,
    newRemainingToday: allowance < unseen ? allowance : unseen,
    streak: computeStreak(progress.studyDays, now),
    studiedToday: progress.studyDays.contains(dayKey(now)),
  );
});

/// Consecutive study days ending today, or ending yesterday if the user has
/// not studied yet today (the streak is still alive until midnight).
int computeStreak(Set<String> days, DateTime now) {
  var cursor = DateTime(now.year, now.month, now.day);
  if (!days.contains(dayKey(cursor))) cursor = cursor.subtract(const Duration(days: 1));
  var streak = 0;
  while (days.contains(dayKey(cursor))) {
    streak++;
    cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
  }
  return streak;
}

/// Share of a deck's cards in review or mastered state (box ≥ 3).
final deckMasteryProvider = Provider.family<double, String>((ref, deckId) {
  final decks = ref.watch(decksProvider).valueOrNull ?? const <Deck>[];
  final deck = decks.where((d) => d.id == deckId).firstOrNull;
  if (deck == null || deck.cards.isEmpty) return 0;
  final progress = ref.watch(progressProvider);
  final learned = deck.cards.where((c) => progress.of(c.id).box >= LeitnerScheduler.knownAtSightBox).length;
  return learned / deck.cards.length;
});
