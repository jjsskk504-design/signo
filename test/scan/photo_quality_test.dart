import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:sign_swipe/scan/quality/frame_analyzer.dart';
import 'package:sign_swipe/scan/quality/gray_frame.dart';
import 'package:sign_swipe/scan/quality/photo_quality.dart';

/// The grayscale analysis copy of [im], as [PhotoQuality.check] makes it.
GrayFrame gray(img.Image im) {
  final r = im.width > PhotoQuality.analysisWidth ? img.copyResize(im, width: PhotoQuality.analysisWidth) : im;
  final rgba = r.convert(numChannels: 4).getBytes(order: img.ChannelOrder.rgba);
  return PhotoQuality.grayFromRgba(Uint8List.fromList(rgba), r.width, r.height);
}

void main() {
  // Real sign photos from the app.
  final photos = [
    'assets/photos/commons-svc-daiso.jpg',
    'assets/photos/commons-svc-eunhaeng.jpg',
    'assets/photos/commons-transit-yeok.jpg',
    'assets/photos/yak9.jpg',
  ].map((p) => img.decodeImage(File(p).readAsBytesSync())!).toList();

  test('sharp, well-lit sign photos pass', () {
    for (final p in photos) {
      final r = PhotoQuality.judge(gray(p));
      expect(r.issues, isEmpty, reason: 'sharpness ${r.sharpness}, brightness ${r.brightness}');
    }
  });

  test('a shaken (blurred) photo is flagged as blurry, not as dark', () {
    for (final p in photos) {
      final blurred = img.gaussianBlur(p.clone(), radius: p.width ~/ 160 + 1);
      final r = PhotoQuality.judge(gray(blurred));
      expect(r.issues, [PhotoIssue.blurry], reason: 'sharpness ${r.sharpness}');
    }
  });

  test('a dark photo is flagged as dark', () {
    for (final p in photos) {
      final r = PhotoQuality.judge(gray(img.adjustColor(p.clone(), brightness: .25)));
      expect(r.issues, contains(PhotoIssue.dark), reason: 'brightness ${r.brightness}');
    }
  });

  test('small letters and no recognized text are reported with their own advice', () {
    final f = gray(photos.first);
    // Lines 1.5 % of a 1000 px tall photo = 15 px letters.
    final small = PhotoQuality.judge(f, textBoxes: const [NRect(.4, .4, .2, .015)], photoHeight: 1000);
    expect(small.issues, [PhotoIssue.smallText]);
    expect(small.textHeightPx, closeTo(15, .01));
    final fine = PhotoQuality.judge(f, textBoxes: const [NRect(.3, .3, .4, .2)], photoHeight: 1000);
    expect(fine.issues, isEmpty);
    expect(PhotoQuality.judge(f, textBoxes: const []).issues, [PhotoIssue.unreadable]);
    for (final i in PhotoIssue.values) {
      expect(i.message, isNotEmpty);
      expect(i.tip, isNotEmpty);
    }
  });

  testWidgets('check() decodes real photo bytes', (tester) async {
    final report = await tester.runAsync(() => PhotoQuality.check(File('assets/photos/commons-svc-daiso.jpg').readAsBytesSync()));
    expect(report!.ok, isTrue);
    final dark = img.encodeJpg(img.adjustColor(photos.first.clone(), brightness: .2));
    final darkReport = await tester.runAsync(() => PhotoQuality.check(Uint8List.fromList(dark)));
    expect(darkReport!.issues, contains(PhotoIssue.dark));
  });
}
