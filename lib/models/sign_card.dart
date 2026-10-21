/// Visual style used to render a signboard when no photo is available.
enum SignStyle { shop, transit, notice, warning, medical }

SignStyle _parseStyle(String? value) => SignStyle.values.firstWhere(
      (s) => s.name == value,
      orElse: () => SignStyle.shop,
    );

/// One meaningful part of a sign's text, e.g. `김밥` in `김밥천국`.
class Morpheme {
  const Morpheme({required this.ko, required this.roman, required this.gloss});

  final String ko;
  final String roman;
  final Map<String, String> gloss;

  factory Morpheme.fromJson(Map<String, dynamic> json) => Morpheme(
        ko: json['ko'] as String,
        roman: json['roman'] as String,
        gloss: Map<String, String>.from(json['gloss'] as Map),
      );

  Map<String, dynamic> toJson() => {'ko': ko, 'roman': roman, 'gloss': gloss};
}

class SignCard {
  const SignCard({
    required this.id,
    required this.deckId,
    required this.textKo,
    required this.romanization,
    required this.meaning,
    this.breakdown = const [],
    this.tip,
    this.level = 1,
    this.style = SignStyle.shop,
    this.color,
    this.imageAsset,
    this.photo,
    this.pronunciation,
  });

  final String id;
  final String deckId;
  final String textKo;
  final String romanization;
  final Map<String, String> meaning;
  final List<Morpheme> breakdown;
  final Map<String, String>? tip;
  final int level;
  final SignStyle style;

  /// Optional ARGB override for the signboard background, e.g. 0xFF1E5AA8.
  final int? color;

  /// Path to a real sign photo bundled with the app. When null the card
  /// is rendered as a styled signboard.
  final String? imageAsset;

  /// Key of a real photo in ; shown whole on
  /// the card and explorable area by area (FR-OCR-13).
  final String? photo;

  /// How the sign is said where no rule tells it (사이시옷 tensing:
  /// 비빔밥 [비빔빱], 치과 [치꽈]); otherwise worked out from [textKo].
  final String? pronunciation;

  factory SignCard.fromJson(Map<String, dynamic> json, String deckId) => SignCard(
        id: json['id'] as String,
        deckId: deckId,
        textKo: json['textKo'] as String,
        romanization: json['romanization'] as String,
        meaning: Map<String, String>.from(json['meaning'] as Map),
        breakdown: (json['breakdown'] as List? ?? const [])
            .map((m) => Morpheme.fromJson(m as Map<String, dynamic>))
            .toList(),
        tip: json['tip'] == null ? null : Map<String, String>.from(json['tip'] as Map),
        level: json['level'] as int? ?? 1,
        style: _parseStyle(json['style'] as String?),
        color: json['color'] == null ? null : int.parse(json['color'] as String),
        imageAsset: json['imageAsset'] as String?,
        photo: json['photo'] as String?,
        pronunciation: json['pronunciation'] as String?,
      );

  /// Used for My Signs; official cards come from decks.json.
  Map<String, dynamic> toJson() => {
        'id': id,
        'textKo': textKo,
        'romanization': romanization,
        'meaning': meaning,
        'breakdown': [for (final m in breakdown) m.toJson()],
        if (tip != null) 'tip': tip,
        'level': level,
        'style': style.name,
        if (color != null) 'color': '0x${color!.toRadixString(16).toUpperCase()}',
        if (photo != null) 'photo': photo,
        if (pronunciation != null) 'pronunciation': pronunciation,
      };

  SignCard copyWith({String? textKo, String? romanization, Map<String, String>? meaning}) => SignCard(
        id: id,
        deckId: deckId,
        textKo: textKo ?? this.textKo,
        romanization: romanization ?? this.romanization,
        meaning: meaning ?? this.meaning,
        breakdown: breakdown,
        tip: tip,
        level: level,
        style: style,
        color: color,
        imageAsset: imageAsset,
        photo: photo,
        // A new spelling is said by the rules again.
        pronunciation: textKo == null || textKo == this.textKo ? pronunciation : null,
      );
}

/// Returns [map]'s value for [lang] (or its base language, so `zh-Hans`
/// finds `zh`), falling back to English (NFR-L10N-02).
String localized(Map<String, String> map, String lang) =>
    map[lang] ?? map[lang.split('-').first] ?? map['en'] ?? (map.isEmpty ? '' : map.values.first);
