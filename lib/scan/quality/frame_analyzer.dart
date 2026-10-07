import 'dart:math';
import 'dart:typed_data';

import 'gray_frame.dart';

/// A rectangle in normalized (0–1) upright frame coordinates.
class NRect {
  const NRect(this.left, this.top, this.width, this.height);

  final double left;
  final double top;
  final double width;
  final double height;

  double get right => left + width;
  double get bottom => top + height;
  double get area => width * height;
  double get centerX => left + width / 2;
  double get centerY => top + height / 2;

  bool containsPoint(double x, double y) => x >= left && x <= right && y >= top && y <= bottom;

  /// Share of this rectangle's area that lies inside [other].
  double overlapRatio(NRect other) {
    final w = max(0.0, min(right, other.right) - max(left, other.left));
    final h = max(0.0, min(bottom, other.bottom) - max(top, other.top));
    return area <= 0 ? 0 : (w * h) / area;
  }

  static NRect union(Iterable<NRect> rects) {
    var l = double.infinity, t = double.infinity, r = -double.infinity, b = -double.infinity;
    for (final x in rects) {
      l = min(l, x.left);
      t = min(t, x.top);
      r = max(r, x.right);
      b = max(b, x.bottom);
    }
    return NRect(l, t, r - l, b - t);
  }

  @override
  String toString() => 'NRect(${left.toStringAsFixed(3)}, ${top.toStringAsFixed(3)}, '
      '${width.toStringAsFixed(3)}×${height.toStringAsFixed(3)})';
}

/// The on-screen guide box (SCR-06 ③): 85 % of the frame width, 4:3, at most
/// 60 % of the height, centred at 45 % of the height.
NRect guideBox(double frameWidth, double frameHeight) {
  final gw = .85 * frameWidth;
  final gh = min(gw * .75, .6 * frameHeight);
  return NRect((frameWidth - gw) / 2 / frameWidth, (frameHeight * .45 - gh / 2) / frameHeight, gw / frameWidth,
      gh / frameHeight);
}

class FrameMetrics {
  const FrameMetrics({
    required this.mean,
    required this.clipped,
    required this.sharpness,
    required this.motion,
    required this.edgeTilt,
  });

  /// Mean luminance (0–255) of the sign region, or of the guide box.
  final double mean;

  /// Share of pixels at 250 or brighter (washed-out highlights).
  final double clipped;

  /// Variance of the Laplacian (contrast-detection focus measure).
  final double sharpness;

  /// Mean absolute difference from the previous frame in the guide box, or
  /// null for the first frame (fallback motion measure without a gyroscope).
  final double? motion;

  /// Rotation in degrees of the dominant straight edges in the guide box,
  /// or null when there are too few consistent edges.
  final double? edgeTilt;
}

/// Measures brightness, focus, motion and edge rotation on [GrayFrame]s.
/// Keeps the previous frame for the frame-difference motion measure.
class FrameAnalyzer {
  Uint8List? _prev;

  void reset() => _prev = null;

  FrameMetrics analyze(GrayFrame f, {NRect? signRegion}) {
    final w = f.width, h = f.height, g = f.data;
    final guide = guideBox(w.toDouble(), h.toDouble());
    final gx0 = (guide.left * w).round(), gy0 = (guide.top * h).round();
    final gx1 = (guide.right * w).round(), gy1 = (guide.bottom * h).round();

    // Motion: difference from the previous frame inside the guide box.
    double? motion;
    final prev = _prev;
    if (prev != null && prev.length == g.length) {
      var s = 0, k = 0;
      for (var y = gy0; y < gy1; y += 2) {
        for (var x = gx0; x < gx1; x += 2) {
          final i = y * w + x;
          s += (g[i] - prev[i]).abs();
          k++;
        }
      }
      motion = k == 0 ? null : s / k;
    }
    _prev = Uint8List.fromList(g);

    // Brightness and focus over the sign when known, else over the guide box.
    var rx0 = gx0, ry0 = gy0, rx1 = gx1, ry1 = gy1;
    if (signRegion != null) {
      final x0 = (signRegion.left * w).floor().clamp(0, w), x1 = (signRegion.right * w).ceil().clamp(0, w);
      final y0 = (signRegion.top * h).floor().clamp(0, h), y1 = (signRegion.bottom * h).ceil().clamp(0, h);
      if (x1 - x0 >= 6 && y1 - y0 >= 6) {
        rx0 = x0;
        rx1 = x1;
        ry0 = y0;
        ry1 = y1;
      }
    }
    var sum = 0, clip = 0, cnt = 0, m = 0;
    var ls = 0.0, ls2 = 0.0;
    for (var y = ry0; y < ry1; y++) {
      for (var x = rx0; x < rx1; x++) {
        final i = y * w + x, v = g[i];
        sum += v;
        if (v >= 250) clip++;
        cnt++;
        if (x > 0 && y > 0 && x < w - 1 && y < h - 1) {
          final l = 4 * v - g[i - 1] - g[i + 1] - g[i - w] - g[i + w];
          ls += l;
          ls2 += l * l;
          m++;
        }
      }
    }
    final mean = cnt == 0 ? 0.0 : sum / cnt;
    final sharp = m == 0 ? 0.0 : ls2 / m - (ls / m) * (ls / m);

    return FrameMetrics(
      mean: mean,
      clipped: cnt == 0 ? 0 : clip / cnt,
      sharpness: sharp,
      motion: motion,
      edgeTilt: edgeRotation(f, gx0, gy0, gx1, gy1),
    );
  }

  /// Rotation of straight edges (text lines, sign borders) from Sobel
  /// gradients averaged on 4θ, so horizontal and vertical lines agree.
  static double? edgeRotation(GrayFrame f, int x0, int y0, int x1, int y1) {
    final w = f.width, h = f.height, g = f.data;
    var s = 0.0, c = 0.0, t = 0.0;
    for (var y = max(1, y0); y < min(h - 1, y1); y++) {
      for (var x = max(1, x0); x < min(w - 1, x1); x++) {
        final i = y * w + x;
        final gx = (g[i - w + 1] + 2 * g[i + 1] + g[i + w + 1]) - (g[i - w - 1] + 2 * g[i - 1] + g[i + w - 1]);
        final gy = (g[i + w - 1] + 2 * g[i + w] + g[i + w + 1]) - (g[i - w - 1] + 2 * g[i - w] + g[i - w + 1]);
        final mag = sqrt(gx * gx + gy * gy);
        if (mag < 180) continue;
        final p = atan2(gy, gx);
        s += mag * sin(4 * p);
        c += mag * cos(4 * p);
        t += mag;
      }
    }
    if (t == 0 || sqrt(s * s + c * c) / t < .2) return null;
    return atan2(s, c) / 4 * 180 / pi;
  }
}
