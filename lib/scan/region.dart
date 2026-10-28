import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show Offset, Rect, Size;

import 'package:image/image.dart' as img;

import 'quality/frame_analyzer.dart' show NRect;
import 'quality/gray_frame.dart';
import 'quality/photo_quality.dart';

/// The area a learner drags out on a photo, and how it is read: the box in
/// the photo's own terms (0–1 of its width and height, whatever size it is
/// shown at or zoomed to), the pixels to cut out for reading, and the text
/// read there put back in the photo's terms.

/// The smallest selection read, on screen: smaller than this is too small
/// to hold readable text.
const minSelectionOnScreen = Size(24, 16);

/// The box between two points dragged on a photo shown at [fitted] size
/// with its top left at [origin] (both in the same, unzoomed coordinates),
/// kept inside the photo.
NRect selectionBox(Offset a, Offset b, Size fitted, Offset origin) {
  double x(double v) => ((v - origin.dx) / fitted.width).clamp(0.0, 1.0);
  double y(double v) => ((v - origin.dy) / fitted.height).clamp(0.0, 1.0);
  final x0 = min(x(a.dx), x(b.dx)), x1 = max(x(a.dx), x(b.dx));
  final y0 = min(y(a.dy), y(b.dy)), y1 = max(y(a.dy), y(b.dy));
  return NRect(x0, y0, x1 - x0, y1 - y0);
}

/// Whether [box] is too small to read at [fitted] size and zoom [zoom].
bool tooSmall(NRect box, Size fitted, double zoom) =>
    box.width * fitted.width * zoom < minSelectionOnScreen.width || box.height * fitted.height * zoom < minSelectionOnScreen.height;

/// The pixels of [box] in a photo of [size]: whole pixels, inside the
/// photo, at least one each way.
Rect pixelRect(NRect box, Size size) {
  final left = (box.left * size.width).floor().clamp(0, max(0, size.width.toInt() - 1));
  final top = (box.top * size.height).floor().clamp(0, max(0, size.height.toInt() - 1));
  final right = ((box.left + box.width) * size.width).ceil().clamp(left + 1, size.width.toInt());
  final bottom = ((box.top + box.height) * size.height).ceil().clamp(top + 1, size.height.toInt());
  return Rect.fromLTRB(left.toDouble(), top.toDouble(), right.toDouble(), bottom.toDouble());
}

/// [inCrop] (0–1 of a cut-out [crop]) in the whole photo's terms.
NRect toPhoto(NRect inCrop, NRect crop) => NRect(
      crop.left + inCrop.left * crop.width,
      crop.top + inCrop.top * crop.height,
      inCrop.width * crop.width,
      inCrop.height * crop.height,
    );

/// How much of [a] lies inside [b] (0–1).
double shareInside(NRect a, NRect b) {
  final w = min(a.left + a.width, b.left + b.width) - max(a.left, b.left);
  final h = min(a.top + a.height, b.top + b.height) - max(a.top, b.top);
  if (w <= 0 || h <= 0 || a.width <= 0 || a.height <= 0) return 0;
  return w * h / (a.width * a.height);
}

/// The indexes of [boxes] mostly (at least [share]) inside [selection], in
/// reading order: row by row, then left to right.
List<int> boxesInside(List<NRect> boxes, NRect selection, {double share = .5}) {
  final inside = [for (var i = 0; i < boxes.length; i++) if (shareInside(boxes[i], selection) >= share) i];
  return readingOrder(inside, boxes);
}

/// [indexes] of [boxes] sorted as read: a box starts a new row when its
/// middle is below the row's first box; within a row, left to right.
List<int> readingOrder(List<int> indexes, List<NRect> boxes) {
  final byTop = [...indexes]..sort((a, b) => boxes[a].top.compareTo(boxes[b].top));
  final rows = <List<int>>[];
  for (final i in byTop) {
    final mid = boxes[i].top + boxes[i].height / 2;
    if (rows.isNotEmpty) {
      final first = boxes[rows.last.first];
      if (mid <= first.top + first.height) {
        rows.last.add(i);
        continue;
      }
    }
    rows.add([i]);
  }
  return [
    for (final row in rows) ...(row..sort((a, b) => boxes[a].left.compareTo(boxes[b].left))),
  ];
}

/// What makes a selected area unfit to read, measured on its own pixels.
enum RegionIssue {
  /// Fewer pixels than letters need.
  tooSmall,

  /// Soft edges: shaken or out of focus.
  blurry,

  /// Too dark to tell the letters from the sign.
  dark,
}

/// The selected area made ready: [jpeg] to read (scaled to [size]), and
/// what is wrong with it, if anything.
typedef PreparedRegion = ({Uint8List jpeg, Size size, RegionIssue? issue, double sharpness, Size pixels});

/// Fewer photo pixels than this on a side is too little to read letters.
const minRegionPixels = 16;

/// Below this the area's edges are soft. Measured on the text areas of
/// the app's own sign photos: sharp ones gave 167 to 14,132, the same areas
/// blurred (radius 3) 14 to 199; so this blocks nearly every blurred one and
/// no sharp one (see region_test.dart). Borderline areas go on to be read,
/// where the reader can still call them blurry.
const regionBlurBelow = 150.0;

/// Mean luminance below this is too dark to read.
const regionDarkBelow = 40.0;

/// [box] (0–1) of the photo in [input], turned upright and cut out: checked
/// for size, sharpness and light on its own pixels, then scaled to between
/// [minLong] (enlarged at most 3×; small text reads better large) and
/// [maxLong] on its long side, as a JPEG of [quality] to read. With
/// [margin], what is sent has a margin around [box] ([withMargin]) so
/// letters at its edges aren't cut; the checks stay on [box] itself. Runs on
/// another isolate where there is one.
PreparedRegion prepareRegion((Uint8List, NRect) input, {int minLong = 0, int maxLong = 1024, int quality = 90, bool margin = false}) {
  final (bytes, box) = input;
  final photo = uprightPhoto(bytes);
  final whole = Size(photo.width.toDouble(), photo.height.toDouble());
  final r = pixelRect(box, whole);
  final checked = img.copyCrop(photo, x: r.left.toInt(), y: r.top.toInt(), width: r.width.toInt(), height: r.height.toInt());
  final pixels = Size(checked.width.toDouble(), checked.height.toDouble());
  final sent = margin ? pixelRect(withMargin(box), whole) : r;
  var part = margin
      ? img.copyCrop(photo, x: sent.left.toInt(), y: sent.top.toInt(), width: sent.width.toInt(), height: sent.height.toInt())
      : checked;

  // Measured at most 640 wide, as the whole-photo check does.
  final probe = checked.width > PhotoQuality.analysisWidth ? img.copyResize(checked, width: PhotoQuality.analysisWidth) : checked;
  final gray = Uint8List(probe.width * probe.height);
  var i = 0;
  for (final p in probe) {
    gray[i++] = (p.r * 77 + p.g * 150 + p.b * 29).toInt() >> 8;
  }
  final (:mean, :sharpness) = PhotoQuality.measure(GrayFrame(probe.width, probe.height, gray), const NRect(0, 0, 1, 1));
  final RegionIssue? issue = min(checked.width, checked.height) < minRegionPixels
      ? RegionIssue.tooSmall
      : mean < regionDarkBelow
          ? RegionIssue.dark
          : sharpness < regionBlurBelow
              ? RegionIssue.blurry
              : null;

  final longest = max(part.width, part.height);
  final k = longest > maxLong ? maxLong / longest : (longest < minLong ? min(3.0, minLong / longest) : 1.0);
  if (k != 1) {
    // Averaging when shrinking keeps strokes crisp and is far quicker than
    // cubic; enlarging small text stays smooth with linear.
    part = img.copyResize(part,
        width: max(1, (part.width * k).round()),
        height: max(1, (part.height * k).round()),
        interpolation: k < 1 ? img.Interpolation.average : img.Interpolation.linear);
  }
  return (
    jpeg: Uint8List.fromList(img.encodeJpg(part, quality: quality)),
    size: Size(part.width.toDouble(), part.height.toDouble()),
    issue: issue,
    sharpness: sharpness,
    pixels: pixels,
  );
}

/// The photos decoded so far, by their bytes: one photo is read area after
/// area, and decoding it is the slow part (on the web it runs on the page's
/// own thread). Each isolate has its own; a copy sent to another isolate is
/// decoded there once.
final _decoded = Expando<img.Image>('decoded photo');

/// [bytes] decoded and turned upright, once per photo. A photo without a
/// turning orientation tag (the web's prepared ones) is used as it is, not
/// copied.
img.Image uprightPhoto(Uint8List bytes) {
  final known = _decoded[bytes];
  if (known != null) return known;
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw const FormatException('Could not open the photo');
  final ifd = decoded.exif.imageIfd;
  final photo = ifd.hasOrientation && ifd.orientation != 1 ? img.bakeOrientation(decoded) : decoded;
  _decoded[bytes] = photo;
  return photo;
}

/// The long side of what the Gemini analysis is sent: one 768 px tile for
/// Gemini (fewer tokens, a quicker answer), ample for the sign chosen.
const analysisMaxLong = 768;

/// For the Gemini analysis: the area with a margin, at most [analysisMaxLong]
/// on its long side, as a JPEG of quality 85 (letters stay sharp, fewer
/// bytes to send than at 90).
PreparedRegion prepareForAnalysis((Uint8List, NRect) input) => prepareRegion(input, maxLong: analysisMaxLong, quality: 85, margin: true);

/// The selected [box] with a margin, so letters at its edges aren't cut: a
/// tenth of its size on each side (at least 1% of the photo), within the photo.
NRect withMargin(NRect box) {
  final dx = max(box.width * .1, .01), dy = max(box.height * .1, .01);
  final left = max(0.0, box.left - dx), top = max(0.0, box.top - dy);
  final right = min(1.0, box.left + box.width + dx), bottom = min(1.0, box.top + box.height + dy);
  return NRect(left, top, right - left, bottom - top);
}

/// For the phone's text recognizer: [box] cut out and enlarged to at least
/// 1200 on its long side (at most 3×).
({Uint8List jpeg, Size size}) cropForReading((Uint8List, NRect) input) {
  final r = prepareRegion(input, minLong: 1200, maxLong: 4096);
  return (jpeg: r.jpeg, size: r.size);
}
