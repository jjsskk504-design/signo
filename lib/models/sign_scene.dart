/// A scene for the home card: the same woman looking at a card's sign where
/// it hangs (assets/content/scenes.json, keyed by card id).
class SignScene {
  const SignScene({required this.asset, required this.width, required this.height, this.mark, this.sign, this.figureRight});

  final String asset;
  final int width;
  final int height;

  /// The question mark beside her head, drawn by the app (the picture has
  /// none), so its place and size can be tuned in the data.
  final SceneMark? mark;

  /// The sign's box [left, top, width, height] in shares of the picture,
  /// where the home card draws its scan corners.
  final List<double>? sign;

  /// How far right she reaches, as a share of the picture's width, so the
  /// card's words keep clear of her.
  final double? figureRight;

  double get aspectRatio => width / height;

  factory SignScene.fromJson(Map<String, dynamic> json) => SignScene(
        asset: json['asset'] as String,
        width: json['width'] as int,
        height: json['height'] as int,
        mark: json['mark'] == null ? null : SceneMark.fromJson(json['mark'] as Map<String, dynamic>),
        sign: (json['sign'] as List?)?.map((v) => (v as num).toDouble()).toList(),
        figureRight: (json['figureRight'] as num?)?.toDouble(),
      );
}

/// Where the question mark goes: its centre as shares of the picture's width
/// and height, and its height as a share of the picture's height.
class SceneMark {
  const SceneMark({required this.x, required this.y, required this.size});

  final double x;
  final double y;
  final double size;

  factory SceneMark.fromJson(Map<String, dynamic> json) =>
      SceneMark(x: (json['x'] as num).toDouble(), y: (json['y'] as num).toDouble(), size: (json['size'] as num).toDouble());
}

/// The same woman alone, cut out of a scene, standing in front of a card's
/// own sign photo when the card has no scene (scenes.json "companion"). A
/// tall photo moves right to make room for her; a wider one fills the card
/// and she stands smaller in front of it, clear of its readable areas when
/// she can be.
class SceneCompanion {
  const SceneCompanion({
    required this.asset,
    required this.width,
    required this.height,
    required this.heightShare,
    required this.photoLeft,
    required this.overHeightShare,
    required this.minHeightShare,
    this.mark,
    this.chin = .55,
  });

  final String asset;
  final int width;
  final int height;

  /// Her height as a share of the card's height beside a tall photo; she
  /// stands at its bottom-left corner.
  final double heightShare;

  /// The room left of a tall photo, as a share of the card's width.
  final double photoLeft;

  /// Her height in front of a photo that fills the card, and the least she
  /// shrinks to in order to keep clear of its readable areas (a quarter less
  /// still where that alone keeps her clear).
  final double overHeightShare;
  final double minHeightShare;

  /// The question mark, in shares of her picture (it may sit above it).
  final SceneMark? mark;

  /// How far down her picture her chin is (a share of its height): her head
  /// and face above it are kept clear of the card's words.
  final double chin;

  double get aspectRatio => width / height;

  factory SceneCompanion.fromJson(Map<String, dynamic> json) => SceneCompanion(
        asset: json['asset'] as String,
        width: json['width'] as int,
        height: json['height'] as int,
        heightShare: (json['heightShare'] as num).toDouble(),
        photoLeft: (json['photoLeft'] as num).toDouble(),
        overHeightShare: (json['overHeightShare'] as num).toDouble(),
        minHeightShare: (json['minHeightShare'] as num).toDouble(),
        mark: json['mark'] == null ? null : SceneMark.fromJson(json['mark'] as Map<String, dynamic>),
        chin: (json['chin'] as num?)?.toDouble() ?? .55,
      );
}
