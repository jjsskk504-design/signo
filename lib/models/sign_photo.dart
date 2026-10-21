import 'dart:ui' show Size;

import '../scan/quality/frame_analyzer.dart' show NRect;

/// Where a bundled photo comes from; shown in Settings → Photo credits.
class PhotoCredit {
  const PhotoCredit({required this.title, required this.artist, required this.license, this.licenseUrl, this.page});

  final String title;
  final String artist;
  final String license;
  final String? licenseUrl;
  final String? page;

  factory PhotoCredit.fromJson(Map<String, dynamic> json) => PhotoCredit(
        title: json['title'] as String? ?? '',
        artist: json['artist'] as String? ?? '',
        license: json['license'] as String? ?? '',
        licenseUrl: json['licenseUrl'] as String?,
        page: json['page'] as String?,
      );
}

/// One readable or meaningful area of a bundled photo (FR-OCR-13): a line of
/// text with its language and prepared translations, or a symbol such as a
/// restroom pictogram with its meaning.
class PhotoAreaInfo {
  const PhotoAreaInfo({required this.box, this.text, this.lang, this.translations = const {}, this.note, this.symbol});

  final NRect box;
  final String? text;

  /// BCP-47 code of [text], null for numbers.
  final String? lang;

  /// [text] in other languages, keyed by app language (en, ja, zh, vi, ko).
  final Map<String, String> translations;

  /// What the text is for, in a sentence, keyed by app language.
  final Map<String, String>? note;

  /// Meaning of a symbol area, keyed by app language.
  final Map<String, String>? symbol;

  bool get isSymbol => symbol != null;

  factory PhotoAreaInfo.fromJson(Map<String, dynamic> json) {
    final b = (json['box'] as List).map((v) => (v as num).toDouble()).toList();
    return PhotoAreaInfo(
      box: NRect(b[0], b[1], b[2], b[3]),
      text: json['text'] as String?,
      lang: json['lang'] as String?,
      translations: json['tr'] == null ? const {} : Map<String, String>.from(json['tr'] as Map),
      note: json['note'] == null ? null : Map<String, String>.from(json['note'] as Map),
      symbol: json['symbol'] == null ? null : Map<String, String>.from(json['symbol'] as Map),
    );
  }

  Map<String, dynamic> toJson() => {
        'box': [box.left, box.top, box.width, box.height],
        if (text != null) 'text': text,
        if (lang != null) 'lang': lang,
        if (translations.isNotEmpty) 'tr': translations,
        if (note != null) 'note': note,
        if (symbol != null) 'symbol': symbol,
      };
}

/// A real sign photo, shown whole (never cropped): bundled with the app
/// ([asset], with a [credit]) or taken by the user for My Signs ([file]).
class SignPhoto {
  const SignPhoto({
    required this.key,
    this.asset,
    this.file,
    required this.width,
    required this.height,
    this.credit,
    this.areas = const [],
    this.edge,
    this.board,
  }) : assert(asset != null || file != null);

  final String key;
  final String? asset;
  final String? file;
  final int width;
  final int height;
  final PhotoCredit? credit;
  final List<PhotoAreaInfo> areas;

  /// The plain colour (ARGB) round a flat sign that fills its photo edge to
  /// edge, so a frame of another shape carries the sign on in that colour
  /// instead of a blur of the photo.
  final int? edge;

  /// The whole signboard (not just its letters) in shares of the photo, for
  /// the home card's scan corners; null where it doesn't stand out
  /// (test/tool/sign_boards_test.dart finds it).
  final NRect? board;

  Size get size => Size(width.toDouble(), height.toDouble());

  factory SignPhoto.fromJson(String key, Map<String, dynamic> json) => SignPhoto(
        key: key,
        asset: json['asset'] as String?,
        file: json['file'] as String?,
        width: json['width'] as int,
        height: json['height'] as int,
        credit: json['credit'] == null ? null : PhotoCredit.fromJson(json['credit'] as Map<String, dynamic>),
        areas: [for (final a in json['areas'] as List? ?? const []) PhotoAreaInfo.fromJson(a as Map<String, dynamic>)],
        edge: json['edge'] == null ? null : int.parse(json['edge'] as String),
        board: switch (json['board']) {
          [final num l, final num t, final num w, final num h] => NRect(l.toDouble(), t.toDouble(), w.toDouble(), h.toDouble()),
          _ => null,
        },
      );

  /// For My Signs; bundled photos are read from photos.json only.
  Map<String, dynamic> toJson() => {
        if (asset != null) 'asset': asset,
        if (file != null) 'file': file,
        'width': width,
        'height': height,
        'areas': [for (final a in areas) a.toJson()],
      };
}
