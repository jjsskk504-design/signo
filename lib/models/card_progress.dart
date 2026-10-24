/// Learning state of a card (FR-SRS-01).
enum CardState { fresh, learning, review, mastered }

/// Per-user Leitner progress for one card. Box 0 means the card is new.
class CardProgress {
  const CardProgress({
    required this.cardId,
    this.box = 0,
    this.state = CardState.fresh,
    this.dueAt,
    this.lapses = 0,
    this.reviewCount = 0,
    this.lastReviewedAt,
    this.lastKnown,
  });

  final String cardId;
  final int box;
  final CardState state;
  final DateTime? dueAt;
  final int lapses;
  final int reviewCount;
  final DateTime? lastReviewedAt;

  /// The learner's last answer: true for "아는 간판", false for "학습할
  /// 간판"; null before one was kept (older records) or before any.
  final bool? lastKnown;

  bool get isNew => box == 0 && reviewCount == 0;

  bool isDue(DateTime now) => !isNew && dueAt != null && !dueAt!.isAfter(now);

  CardProgress copyWith({
    int? box,
    CardState? state,
    DateTime? dueAt,
    int? lapses,
    int? reviewCount,
    DateTime? lastReviewedAt,
    bool? lastKnown,
  }) =>
      CardProgress(
        cardId: cardId,
        box: box ?? this.box,
        state: state ?? this.state,
        dueAt: dueAt ?? this.dueAt,
        lapses: lapses ?? this.lapses,
        reviewCount: reviewCount ?? this.reviewCount,
        lastReviewedAt: lastReviewedAt ?? this.lastReviewedAt,
        lastKnown: lastKnown ?? this.lastKnown,
      );

  Map<String, dynamic> toJson() => {
        'cardId': cardId,
        'box': box,
        'state': state.name,
        'dueAt': dueAt?.toIso8601String(),
        'lapses': lapses,
        'reviewCount': reviewCount,
        'lastReviewedAt': lastReviewedAt?.toIso8601String(),
        if (lastKnown != null) 'lastKnown': lastKnown,
      };

  factory CardProgress.fromJson(Map<String, dynamic> json) => CardProgress(
        cardId: json['cardId'] as String,
        box: json['box'] as int? ?? 0,
        state: CardState.values.firstWhere(
          (s) => s.name == json['state'],
          orElse: () => CardState.fresh,
        ),
        dueAt: _date(json['dueAt']),
        lapses: json['lapses'] as int? ?? 0,
        reviewCount: json['reviewCount'] as int? ?? 0,
        lastReviewedAt: _date(json['lastReviewedAt']),
        lastKnown: json['lastKnown'] as bool?,
      );

  static DateTime? _date(Object? v) => v == null ? null : DateTime.parse(v as String);
}
