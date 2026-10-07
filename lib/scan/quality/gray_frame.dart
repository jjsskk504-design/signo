import 'dart:typed_data';

/// A small upright grayscale copy of a camera frame used for quality checks
/// (FR-CAM-12: analyze a 240 px wide frame, never the full preview).
class GrayFrame {
  GrayFrame(this.width, this.height, this.data) : assert(data.length == width * height);

  final int width;
  final int height;
  final Uint8List data;

  static const analysisWidth = 240;

  /// Builds an upright frame from a luminance plane (Android NV21/YUV Y plane).
  ///
  /// [rotation] is the clockwise rotation in degrees (0/90/180/270) needed to
  /// make the sensor image upright, as used for ML Kit's InputImageRotation.
  /// Each output pixel averages a 2×2 sample of its source block, which keeps
  /// the sharpness measure close to an area-averaged downscale.
  factory GrayFrame.fromLuma(
    Uint8List luma, {
    required int width,
    required int height,
    required int rowStride,
    int rotation = 0,
    int targetWidth = analysisWidth,
  }) {
    final quarter = (rotation ~/ 90) % 4;
    final upW = quarter.isOdd ? height : width;
    final upH = quarter.isOdd ? width : height;
    final tw = targetWidth;
    final th = (tw * upH / upW).round().clamp(1, 4096);
    final out = Uint8List(tw * th);
    final sx = upW / tw, sy = upH / th;

    int sample(int u, int v) {
      if (u >= upW) u = upW - 1;
      if (v >= upH) v = upH - 1;
      int x, y;
      switch (quarter) {
        case 1:
          x = v;
          y = height - 1 - u;
        case 2:
          x = width - 1 - u;
          y = height - 1 - v;
        case 3:
          x = width - 1 - v;
          y = u;
        default:
          x = u;
          y = v;
      }
      return luma[y * rowStride + x];
    }

    for (var ty = 0; ty < th; ty++) {
      final v0 = (ty * sy).floor(), v1 = ((ty + .5) * sy).floor();
      for (var tx = 0; tx < tw; tx++) {
        final u0 = (tx * sx).floor(), u1 = ((tx + .5) * sx).floor();
        out[ty * tw + tx] = (sample(u0, v0) + sample(u1, v0) + sample(u0, v1) + sample(u1, v1)) >> 2;
      }
    }
    return GrayFrame(tw, th, out);
  }

  /// Builds an upright frame from a BGRA image (iOS camera stream).
  factory GrayFrame.fromBgra(
    Uint8List bgra, {
    required int width,
    required int height,
    required int rowStride,
    int rotation = 0,
    int targetWidth = analysisWidth,
  }) {
    final luma = Uint8List(width * height);
    for (var y = 0; y < height; y++) {
      final row = y * rowStride;
      for (var x = 0; x < width; x++) {
        final i = row + x * 4;
        luma[y * width + x] = (bgra[i] * 29 + bgra[i + 1] * 150 + bgra[i + 2] * 77) >> 8;
      }
    }
    return GrayFrame.fromLuma(luma,
        width: width, height: height, rowStride: width, rotation: rotation, targetWidth: targetWidth);
  }
}
