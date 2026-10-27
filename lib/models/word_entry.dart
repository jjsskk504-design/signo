import '../scan/quality/frame_analyzer.dart' show NRect;
import 'sign_photo.dart';

/// How well a saved word is known, from its review history.
enum WordStatus {
  /// Not reviewed yet, or missed the last time.
  unknown,

  /// Recalled lately, but not yet [WordEntry.learnedAfter] times in a row.
  learning,

  /// Recalled [WordEntry.learnedAfter] times in a row.
  learned,
}

/// A word saved to the user's word book, with the sign it was seen on.
class WordEntry {
  const WordEntry({
    required this.id,
    required this.text,
    required this.meaning,
    required this.savedAt,
    this.cardId,
    this.postId,
    this.photo,
    this.box,
    this.imageUrl,
    this.right = 0,
    this.wrong = 0,
    this.streak = 0,
    this.lastReviewedAt,
  });

  static const learnedAfter = 3;

  /// Stable id: `card:<id>`, `post:<id>` or `photo:<photo key>:<text>`.
  final String id;

  /// The text as written on the sign.
  final String text;

  /// Its meaning in the app language when it was saved.
  final String meaning;
  final DateTime savedAt;

  /// The study card this word is, when it is one.
  final String? cardId;

  /// The community post it came from.
  final int? postId;

  /// The sign photo it was read from (a bundled or kept photo) and where
  /// on it the word is.
  final SignPhoto? photo;
  final NRect? box;

  /// A community photo.
  final String? imageUrl;

  final int right;
  final int wrong;

  /// Correct answers in a row.
  final int streak;
  final DateTime? lastReviewedAt;

  WordStatus get status {
    if (streak >= learnedAfter) return WordStatus.learned;
    if (streak == 0) return WordStatus.unknown;
    return WordStatus.learning;
  }

  /// The id used for the daily mission: a card's own id, so studying the
  /// same sign in a session and in the word book counts once.
  String get studyId => cardId ?? id;

  WordEntry reviewed({required bool knew, required DateTime at}) => WordEntry(
        id: id,
        text: text,
        meaning: meaning,
        savedAt: savedAt,
        cardId: cardId,
        postId: postId,
        photo: photo,
        box: box,
        imageUrl: imageUrl,
        right: right + (knew ? 1 : 0),
        wrong: wrong + (knew ? 0 : 1),
        streak: knew ? streak + 1 : 0,
        lastReviewedAt: at,
      );

  /// This entry with its bundled photo matched to the app's current [photos]
  /// (by key): a photo that was replaced shows the new one, with the word's
  /// own area on it; one that was removed is dropped (the word stays). Itself
  /// when nothing changed, and for the user's own photos.
  WordEntry withCurrentPhoto(Map<String, SignPhoto> photos) {
    final p = photo;
    if (p == null || p.asset == null) return this;
    final now = photos[p.key];
    if (now != null && now.asset == p.asset) return this;
    String plain(String s) => s.replaceAll(RegExp(r'\s'), '');
    final area = now?.areas.where((a) => a.text != null && plain(a.text!).contains(plain(text))).firstOrNull;
    return WordEntry(
      id: id,
      text: text,
      meaning: meaning,
      savedAt: savedAt,
      cardId: cardId,
      postId: postId,
      photo: now,
      box: now == null ? null : area?.box,
      imageUrl: imageUrl,
      right: right,
      wrong: wrong,
      streak: streak,
      lastReviewedAt: lastReviewedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'meaning': meaning,
        'savedAt': savedAt.toIso8601String(),
        if (cardId != null) 'cardId': cardId,
        if (postId != null) 'postId': postId,
        if (photo != null) 'photo': {'key': photo!.key, ...photo!.toJson()..remove('areas')},
        if (box != null) 'box': [box!.left, box!.top, box!.width, box!.height],
        if (imageUrl != null) 'imageUrl': imageUrl,
        'right': right,
        'wrong': wrong,
        'streak': streak,
        if (lastReviewedAt != null) 'lastReviewedAt': lastReviewedAt!.toIso8601String(),
      };

  factory WordEntry.fromJson(Map<String, dynamic> j) {
    final p = j['photo'] as Map<String, dynamic>?;
    final b = (j['box'] as List?)?.map((v) => (v as num).toDouble()).toList();
    return WordEntry(
      id: j['id'] as String,
      text: j['text'] as String,
      meaning: j['meaning'] as String? ?? '',
      savedAt: DateTime.parse(j['savedAt'] as String),
      cardId: j['cardId'] as String?,
      postId: j['postId'] as int?,
      photo: p == null ? null : SignPhoto.fromJson(p['key'] as String, p),
      box: b == null ? null : NRect(b[0], b[1], b[2], b[3]),
      imageUrl: j['imageUrl'] as String?,
      right: j['right'] as int? ?? 0,
      wrong: j['wrong'] as int? ?? 0,
      streak: j['streak'] as int? ?? 0,
      lastReviewedAt: j['lastReviewedAt'] == null ? null : DateTime.parse(j['lastReviewedAt'] as String),
    );
  }
}

/// Review order: words missed most often first, then words not known yet,
/// then the ones reviewed longest ago.
List<WordEntry> reviewOrder(Iterable<WordEntry> words) {
  final list = [...words];
  list.sort((a, b) {
    final byWrong = b.wrong.compareTo(a.wrong);
    if (byWrong != 0) return byWrong;
    final byStatus = a.status.index.compareTo(b.status.index);
    if (byStatus != 0) return byStatus;
    final at = a.lastReviewedAt ?? DateTime(0), bt = b.lastReviewedAt ?? DateTime(0);
    return at.compareTo(bt);
  });
  return list;
}
