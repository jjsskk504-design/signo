import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:sign_swipe/scan/quality/frame_analyzer.dart' show NRect;
import 'package:sign_swipe/scan/region.dart';

/// Preparing a selected area for the analysis, as the web app does (on a
/// photo the browser made 2400 px on its long side): how long it takes and
/// how much is sent, before (1024 px, quality 90, cubic, the photo decoded
/// and copied for every area) and now (768 px with a margin, quality 85,
/// averaged, the photo decoded once). Prints the times measured in this
/// test run; writes both JPEGs to BENCH_OUT_BEFORE / BENCH_OUT_AFTER when
/// set, to send the same bytes to Gemini.
void main() {
  test('the analysis gets a smaller picture, sooner, still sharp', () {
    final source = img.decodeJpg(File('assets/photos/keopi.jpg').readAsBytesSync())!;
    final photo = img.copyResize(source, width: 2400, interpolation: img.Interpolation.average);
    // The 커피숍 / COFFEE SHOP sign, as a learner might drag over it.
    const box = NRect(.05, .22, .9, .5);

    // Before: as it was (a cubic resize to 1024 at quality 90, the photo decoded and baked each time).
    Uint8List before(Uint8List bytes) {
      final decoded = img.bakeOrientation(img.decodeImage(bytes)!);
      final r = pixelRect(box, Size(decoded.width.toDouble(), decoded.height.toDouble()));
      final part = img.copyCrop(decoded, x: r.left.toInt(), y: r.top.toInt(), width: r.width.toInt(), height: r.height.toInt());
      final k = 1024 / part.width;
      return Uint8List.fromList(img.encodeJpg(img.copyResize(part, width: 1024, height: (part.height * k).round(), interpolation: img.Interpolation.cubic), quality: 90));
    }

    int ms(void Function() f) {
      final sw = Stopwatch()..start();
      f();
      return sw.elapsedMilliseconds;
    }

    // A fresh copy of the photo per run, so no decoded copy is reused unless meant.
    Uint8List fresh() => Uint8List.fromList(img.encodeJpg(photo, quality: 92));
    before(fresh());
    prepareForAnalysis((fresh(), box));
    late Uint8List old;
    final beforeMs = ms(() => old = before(fresh()));
    final again = fresh();
    late PreparedRegion first, second;
    final firstMs = ms(() => first = prepareForAnalysis((again, box)));
    final secondMs = ms(() => second = prepareForAnalysis((again, const NRect(.3, .3, .4, .3))));
    final oldImg = img.decodeJpg(old)!, newImg = img.decodeJpg(first.jpeg)!;
    // ignore: avoid_print
    print('before: ${oldImg.width}x${oldImg.height}, ${(old.length / 1024).round()} KB, $beforeMs ms | '
        'after: ${newImg.width}x${newImg.height}, ${(first.jpeg.length / 1024).round()} KB, first area $firstMs ms, '
        'next area on the same photo $secondMs ms (${second.size.width.toInt()}x${second.size.height.toInt()})');

    expect(newImg.width, lessThanOrEqualTo(analysisMaxLong));
    expect(first.jpeg.length, lessThan(old.length), reason: 'fewer bytes to send');
    expect(first.issue, isNull, reason: 'still sharp enough to read');
    final out = Platform.environment['BENCH_OUT_BEFORE'];
    if (out != null) File(out).writeAsBytesSync(old);
    final outAfter = Platform.environment['BENCH_OUT_AFTER'];
    if (outAfter != null) File(outAfter).writeAsBytesSync(first.jpeg);
  });
}
