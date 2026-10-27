import 'dart:math';
import 'dart:ui' show Offset, Rect, Size;

import 'quality/frame_analyzer.dart' show NRect;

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
