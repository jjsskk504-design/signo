import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:sign_swipe/models/sign_photo.dart';
import 'package:sign_swipe/scan/quality/frame_analyzer.dart';
import 'package:sign_swipe/scan/region.dart';
import 'package:sign_swipe/ui/screens/card_photo_page.dart';

/// The area dragged out, in the photo's terms; what is cut out to read it;
/// the text found put back; and which of a photo's readings fall inside.
void main() {
  test('a drag becomes a box in the photo, whichever way it went, kept inside it', () {
    // A 400 × 300 photo shown with its top left at (20, 50).
    const fitted = Size(400, 300), origin = Offset(20, 50);
    final b = selectionBox(const Offset(220, 200), const Offset(120, 125), fitted, origin);
    expect([b.left, b.top, b.width, b.height], [.25, .25, .25, .25]);
    final edge = selectionBox(const Offset(0, 0), const Offset(500, 80), fitted, origin);
    expect([edge.left, edge.top, edge.width], [0, 0, 1]);
    expect(edge.height, closeTo(30 / 300, 1e-9));
  });

  test('too small means under 24 × 16 on screen, at any zoom', () {
    const box = NRect(.1, .1, .05, .05), fitted = Size(400, 300); // 20 × 15
    expect(tooSmall(box, fitted, 1), isTrue);
    expect(tooSmall(box, fitted, 2), isFalse, reason: '40 × 30 zoomed in');
  });

  test('the pixels to cut out: whole, inside the photo, at least one', () {
    const size = Size(1200, 1600);
    expect(pixelRect(const NRect(.25, .5, .5, .25), size), const Rect.fromLTRB(300, 800, 900, 1200));
    expect(pixelRect(const NRect(.999, .999, 0, 0), size).width, 1);
    expect(pixelRect(const NRect(.9, .9, .5, .5), size).right, 1200);
  });

  test('text found in the cut-out is put back in the whole photo', () {
    final b = toPhoto(const NRect(.5, .5, .5, .5), const NRect(.2, .4, .4, .2));
    expect(b.left, closeTo(.4, 1e-9));
    expect(b.top, closeTo(.5, 1e-9));
    expect(b.width, closeTo(.2, 1e-9));
    expect(b.height, closeTo(.1, 1e-9));
  });

  test('only what is mostly inside the box, in reading order', () {
    const boxes = [
      NRect(.6, .1, .2, .06), // right, top
      NRect(.1, .12, .2, .05), // left, same row
      NRect(.1, .3, .3, .05), // next row
      NRect(.5, .8, .2, .05), // outside
      NRect(.75, .3, .3, .05), // half out
    ];
    final inside = boxesInside(boxes, const NRect(0, 0, .85, .5));
    expect(inside, [1, 0, 2]);
    expect(shareInside(boxes[4], const NRect(0, 0, .85, .5)), closeTo(1 / 3, 1e-9));
  });

  group('study card photos: their own readings inside the box', () {
    List<PhotoAreaInfo> areas() => [
          const PhotoAreaInfo(box: NRect(.1, .1, .3, .1), text: '유양', lang: 'ko', translations: {'en': 'Yuyang', 'ja': 'ユヤン'}, note: {'en': 'A name'}),
          const PhotoAreaInfo(box: NRect(.45, .1, .3, .1), text: '수산', lang: 'ko', translations: {'en': 'Seafood'}),
          const PhotoAreaInfo(box: NRect(.1, .7, .2, .1), symbol: {'en': 'Fish'}),
        ];

    test('one text: that one', () {
      final a = areas();
      expect(CardPhotoPage.readRegion(a, const NRect(.05, .05, .4, .2)), 0);
      expect(a, hasLength(3), reason: 'nothing added');
    });

    test('several: joined in reading order, with what they share', () {
      final a = areas();
      final i = CardPhotoPage.readRegion(a, const NRect(.05, .05, .8, .2));
      expect(i, 3);
      expect(a[3].text, '유양 수산');
      expect(a[3].translations, {'en': 'Yuyang / Seafood'});
      expect(a[3].note, isNull, reason: "one area's note is not about both");
      expect(a[3].box.left, .1);
      expect(a[3].box.width, closeTo(.65, 1e-9));
    });

    test('a symbol alone, part of a line, or nothing', () {
      expect(CardPhotoPage.readRegion(areas(), const NRect(.05, .65, .3, .2)), 2);
      expect(CardPhotoPage.readRegion(areas(), const NRect(.1, .1, .1, .1)), isNull, reason: 'a third of a word');
      expect(CardPhotoPage.readRegion(areas(), const NRect(.5, .4, .3, .2)), isNull);
    });
  });

  test('the phone cuts out just the box, enlarged to read', () {
    // A 400 × 300 photo, red, with a green patch at 100–300 × 150–225.
    final photo = img.Image(width: 400, height: 300);
    img.fill(photo, color: img.ColorRgb8(255, 0, 0));
    img.fillRect(photo, x1: 100, y1: 150, x2: 299, y2: 224, color: img.ColorRgb8(0, 255, 0));
    final crop = cropForReading((Uint8List.fromList(img.encodePng(photo)), const NRect(.25, .5, .5, .25)));
    // 200 × 75 cut out, enlarged 3× (at most) toward 1200 on its long side.
    expect(crop.size, const Size(600, 225));
    final read = img.decodeJpg(crop.jpeg)!;
    for (final (x, y) in [(5, 5), (300, 112), (594, 219)]) {
      final p = read.getPixel(x, y);
      expect(p.g, greaterThan(200), reason: 'only the green patch, at ($x, $y)');
      expect(p.r, lessThan(60));
    }
  });

  test("on the app's own sign photos: each card's sign passes, the same blurred is caught", () {
    final photos = (jsonDecode(File('assets/content/photos.json').readAsStringSync()) as Map)['photos'] as Map;
    final decks = (jsonDecode(File('assets/content/decks.json').readAsStringSync()) as Map)['decks'] as List;
    String plain(String s) => s.replaceAll(RegExp(r'\s'), '');
    // Real photos whose sign is legible but softer than the check allows
    // (an old phone camera; a small shop name): the check sends them back.
    const soft = {'notice-wiheom', 'med-yakguk'};
    final sendBack = <String>[];
    var caught = 0, n = 0;
    for (final d in decks) {
      for (final c in (d as Map)['cards'] as List) {
        final m = photos[(c as Map)['photo']] as Map;
        final own = [for (final a in m['areas'] as List) if ((a as Map)['text'] != null && plain(a['text'] as String).contains(plain(c['textKo'] as String))) a];
        final b = (own.first['box'] as List).map((v) => (v as num).toDouble()).toList();
        final box = NRect(max(0, b[0] - .02), max(0, b[1] - .02), min(1 - max(0, b[0] - .02), b[2] + .04), min(1 - max(0, b[1] - .02), b[3] + .04));
        final bytes = File(m['asset'] as String).readAsBytesSync();
        if (prepareRegion((bytes, box)).issue != null) sendBack.add(c['id'] as String);
        final blurred = Uint8List.fromList(img.encodeJpg(img.gaussianBlur(img.decodeImage(bytes)!, radius: 3)));
        if (prepareRegion((blurred, box)).issue == RegionIssue.blurry) caught++;
        n++;
      }
    }
    expect(sendBack.toSet(), soft, reason: 'no other sharp sign sent back');
    // The rest go on to the reader, which can still call them blurry.
    expect(caught / n, greaterThanOrEqualTo(.85), reason: 'blurred ones caught: $caught of $n');
  });
}
