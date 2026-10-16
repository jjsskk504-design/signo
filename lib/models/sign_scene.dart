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
