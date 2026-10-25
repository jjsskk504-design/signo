import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'frame_analyzer.dart';
import 'gray_frame.dart';

/// Problems found in a taken or chosen photo, most important first.
enum PhotoIssue {
  /// Shaken or out of focus: the text edges are soft.
  blurry,

  /// Too dark to read reliably.
  dark,

  /// The letters are too few pixels tall for text recognition.
  smallText,

  /// Text recognition ran and found nothing.
  unreadable;

  /// What went wrong, in one sentence (an l10n key).
  String get message => switch (this) {
        blurry => 'The photo is shaky or blurry. Hold the camera steady and take it again.',
        dark => 'The photo is dark. Take it again somewhere brighter.',
        smallText => "The sign's letters are small. Move a little closer to the sign.",
        unreadable => 'The letters are hard to read. Retake it so the sign is clear.',
      };

  /// A practical tip for the next try (an l10n key).
  String get tip => switch (this) {
        blurry => 'Brace your elbows or lean on something, and tap the sign to focus before shooting.',
        dark => 'Turn on the flash, or stand where light falls on the sign.',
        smallText => 'Fill most of the frame with the sign instead of zooming in afterwards.',
        unreadable => 'Shoot the sign straight on, without glare, with the whole text inside the frame.',
      };
}

/// The result of checking a photo, with the measurements behind it.
class PhotoQualityReport {
  const PhotoQualityReport({
    required this.issues,
    required this.sharpness,
    required this.brightness,
    this.textHeightPx,
  });

  final List<PhotoIssue> issues;

  /// Variance of the Laplacian over the text (or the middle of the photo)
  /// at [PhotoQuality.analysisWidth] px: higher is sharper.
  final double sharpness;

  /// Mean luminance (0–255) over the same region.
  final double brightness;

  /// Height in photo pixels of the tallest recognized line, when known.
  final double? textHeightPx;

  bool get ok => issues.isEmpty;
}

/// Checks a whole photo after it is taken or chosen (the camera screen
/// checks live frames separately). Measures real sharpness and brightness
/// from the pixels, letter size from the recognized lines, and whether
/// recognition found anything at all.
abstract final class PhotoQuality {
  /// Width the photo is reduced to before measuring.
  static const analysisWidth = 640;

  /// Below this the text edges are soft (measured on sharp and blurred
  /// copies of the app's sign photos; see photo_quality_test.dart).
  static const blurBelow = 220.0;

  /// Mean luminance below this is too dark.
  static const darkBelow = 55.0;

  /// Text lines shorter than this many photo pixels are hard for OCR.
  static const minTextPx = 22.0;

  /// Decodes [bytes] (any format the platform can read) at analysis size
  /// and checks it. [textBoxes] are the recognized lines (normalized) when
  /// OCR ran, an empty list when it ran and found nothing, or null when it
  /// didn't run (the web build).
  static Future<PhotoQualityReport> check(Uint8List bytes, {List<NRect>? textBoxes, ui.Size? photoSize}) async {
    // Reduce big photos, but never enlarge small ones: enlarging softens
    // edges just like blur does. The size comes with the decode, which the
    // web supports too (it has no ImageDescriptor.width); the codec takes
    // the buffer over.
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final codec = await ui.instantiateImageCodecWithSize(buffer, getTargetSize: (w, h) => ui.TargetImageSize(width: min(analysisWidth, w)));
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    try {
      final rgba = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      final frame = grayFromRgba(rgba.buffer.asUint8List(), image.width, image.height);
      return judge(frame, textBoxes: textBoxes, photoHeight: photoSize?.height);
    } finally {
      image.dispose();
    }
  }

  static GrayFrame grayFromRgba(Uint8List rgba, int width, int height) {
    final g = Uint8List(width * height);
    for (var i = 0, j = 0; j < g.length; i += 4, j++) {
      g[j] = (rgba[i] * 77 + rgba[i + 1] * 150 + rgba[i + 2] * 29) >> 8;
    }
    return GrayFrame(width, height, g);
  }

  /// Checks a grayscale copy of the photo. [photoHeight] is the original
  /// height in pixels, to turn normalized line heights into pixels.
  static PhotoQualityReport judge(GrayFrame f, {List<NRect>? textBoxes, double? photoHeight}) {
    // Measure where the text is; without text, the middle of the photo.
    final region = textBoxes == null || textBoxes.isEmpty ? const NRect(.15, .15, .7, .7) : _pad(NRect.union(textBoxes));
    final (:mean, :sharpness) = measure(f, region);

    double? textPx;
    if (textBoxes != null && textBoxes.isNotEmpty && photoHeight != null) {
      textPx = textBoxes.map((b) => b.height * photoHeight).reduce(max);
    }

    final issues = <PhotoIssue>[
      if (sharpness < blurBelow) PhotoIssue.blurry,
      if (mean < darkBelow) PhotoIssue.dark,
      if (textPx != null && textPx < minTextPx) PhotoIssue.smallText,
      if (textBoxes != null && textBoxes.isEmpty) PhotoIssue.unreadable,
    ];
    return PhotoQualityReport(issues: issues, sharpness: sharpness, brightness: mean, textHeightPx: textPx);
  }

  static NRect _pad(NRect r) {
    final l = max(0.0, r.left - .02), t = max(0.0, r.top - .02);
    return NRect(l, t, min(1.0, r.right + .02) - l, min(1.0, r.bottom + .02) - t);
  }

  /// Mean luminance and variance of the Laplacian inside [r].
  static ({double mean, double sharpness}) measure(GrayFrame f, NRect r) {
    final w = f.width, h = f.height, g = f.data;
    final x0 = (r.left * w).floor().clamp(1, w - 2), x1 = (r.right * w).ceil().clamp(2, w - 1);
    final y0 = (r.top * h).floor().clamp(1, h - 2), y1 = (r.bottom * h).ceil().clamp(2, h - 1);
    var sum = 0, n = 0;
    var ls = 0.0, ls2 = 0.0;
    for (var y = y0; y < y1; y++) {
      for (var x = x0; x < x1; x++) {
        final i = y * w + x, v = g[i];
        sum += v;
        final l = 4 * v - g[i - 1] - g[i + 1] - g[i - w] - g[i + w];
        ls += l;
        ls2 += l * l;
        n++;
      }
    }
    if (n == 0) return (mean: 0, sharpness: 0);
    return (mean: sum / n, sharpness: ls2 / n - (ls / n) * (ls / n));
  }
}
