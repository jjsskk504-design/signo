import '../models/card_progress.dart';

/// Leitner-box spaced repetition (PRD §7.4, FR-SRS-02~05).
class LeitnerScheduler {
  const LeitnerScheduler();

  /// Review interval for each box. Index 0 (new) is unused.
  static const intervals = <Duration>[
    Duration.zero,
    Duration(minutes: 10),
    Duration(days: 1),
    Duration(days: 3),
    Duration(days: 7),
    Duration(days: 14),
    Duration(days: 30),
  ];

  static const maxBox = 6;
  static const masteredRecheck = Duration(days: 90);

  /// Box a brand-new card jumps to when known without flipping (FR-SRS-04).
  static const knownAtSightBox = 3;

  CardProgress onKnown(CardProgress p, {required bool flipped, required DateTime now}) {
    final wasTop = p.box == maxBox;
    final box = (p.box == 0 && !flipped) ? knownAtSightBox : (p.box + 1).clamp(1, maxBox);
    final mastered = wasTop && box == maxBox;
    return p.copyWith(
      box: box,
      state: mastered ? CardState.mastered : _stateFor(box),
      dueAt: now.add(mastered ? masteredRecheck : intervals[box]),
      reviewCount: p.reviewCount + 1,
      lastReviewedAt: now,
      lastKnown: true,
    );
  }

  CardProgress onUnknown(CardProgress p, {required DateTime now}) => p.copyWith(
        box: 1,
        state: CardState.learning,
        dueAt: now.add(intervals[1]),
        // A miss on a never-seen card is not a lapse; it was never learned.
        lapses: p.isNew ? p.lapses : p.lapses + 1,
        reviewCount: p.reviewCount + 1,
        lastReviewedAt: now,
        lastKnown: false,
      );

  static CardState _stateFor(int box) => box <= 2 ? CardState.learning : CardState.review;
}
