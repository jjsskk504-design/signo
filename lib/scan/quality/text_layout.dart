import 'frame_analyzer.dart';

/// Where the recognized Korean text sits relative to the guide box
/// (FR-CAM-04, FR-CAM-05, FR-CAM-07). Inputs are ML Kit text-line boxes in
/// normalized upright frame coordinates.
class TextLayout {
  const TextLayout({
    required this.region,
    required this.cutOff,
    required this.coverage,
    required this.tooClose,
    required this.glyphPx,
  });

  /// Union of the text lines that belong to the sign in the guide box.
  final NRect region;

  /// A text line touches the frame edge, so part of the sign is outside.
  final bool cutOff;

  /// Sign area as a share of the guide box area.
  final double coverage;

  /// The sign is larger than the guide box.
  final bool tooClose;

  /// Median text-line height in capture pixels.
  final double glyphPx;

  static const edgeMargin = .01;
  static const closeFactor = 1.08;

  /// Returns null when no Korean text line belongs to the guide box.
  static TextLayout? from(List<NRect> lines, NRect guide, {required double captureHeightPx}) {
    final inGuide = lines
        .where((b) => guide.containsPoint(b.centerX, b.centerY) || b.overlapRatio(guide) >= .12)
        .toList();
    if (inGuide.isEmpty) return null;
    final region = NRect.union(inGuide);
    final heights = inGuide.map((b) => b.height).toList()..sort();
    final cut = inGuide.any((b) =>
        b.left <= edgeMargin || b.top <= edgeMargin || b.right >= 1 - edgeMargin || b.bottom >= 1 - edgeMargin);
    return TextLayout(
      region: region,
      cutOff: cut,
      coverage: region.area / guide.area,
      tooClose: region.width > closeFactor * guide.width || region.height > closeFactor * guide.height,
      glyphPx: heights[heights.length ~/ 2] * captureHeightPx,
    );
  }
}
