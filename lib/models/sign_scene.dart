/// A scene for the home card: the same woman looking at a card's sign where
/// it hangs (assets/content/scenes.json, keyed by card id).
class SignScene {
  const SignScene({required this.asset, required this.width, required this.height, this.mark});

  final String asset;
  final int width;
  final int height;

  /// The question mark beside her head, drawn by the app (the picture has
  /// none), so its place and size can be tuned in the data.
  final SceneMark? mark;

  double get aspectRatio => width / height;

  factory SignScene.fromJson(Map<String, dynamic> json) => SignScene(
        asset: json['asset'] as String,
        width: json['width'] as int,
        height: json['height'] as int,
        mark: json['mark'] == null ? null : SceneMark.fromJson(json['mark'] as Map<String, dynamic>),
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
/// own sign photo when the card has no scene (scenes.json "companion"). The
/// photo moves right to make room for her, so she hides little of it.
class SceneCompanion {
  const SceneCompanion({
    required this.asset,
    required this.width,
    required this.height,
    required this.heightShare,
    required this.photoLeft,
    this.mark,
  });

  final String asset;
  final int width;
  final int height;

  /// Her height as a share of the card's height; she stands at its
  /// bottom-left corner.
  final double heightShare;

  /// The room left of the sign photo, as a share of the card's width.
  final double photoLeft;

  /// The question mark, in shares of her picture (it may sit above it).
  final SceneMark? mark;

  double get aspectRatio => width / height;

  factory SceneCompanion.fromJson(Map<String, dynamic> json) => SceneCompanion(
        asset: json['asset'] as String,
        width: json['width'] as int,
        height: json['height'] as int,
        heightShare: (json['heightShare'] as num).toDouble(),
        photoLeft: (json['photoLeft'] as num).toDouble(),
        mark: json['mark'] == null ? null : SceneMark.fromJson(json['mark'] as Map<String, dynamic>),
      );
}
