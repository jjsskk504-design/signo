import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/scan/motion_monitor.dart';
import 'package:sign_swipe/scan/quality/capture_quality.dart';
import 'package:sign_swipe/scan/quality/frame_analyzer.dart';
import 'package:sign_swipe/scan/quality/gray_frame.dart';
import 'package:sign_swipe/scan/quality/text_layout.dart';

/// White frame with dark horizontal bars rotated by [deg] around the centre,
/// like lines of text on a sign.
GrayFrame bars({int w = 240, int h = 320, double deg = 0, int bg = 230, int fg = 30, double blur = 0}) {
  final d = Uint8List(w * h);
  final a = deg * pi / 180, c = cos(a), s = sin(a);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      // coordinate along the text-line normal
      final v = -(x - w / 2) * s + (y - h / 2) * c;
      final band = (v / 14).floor().isEven;
      d[y * w + x] = band ? fg : bg;
    }
  }
  if (blur > 0) return boxBlur(GrayFrame(w, h, d), blur.round());
  return GrayFrame(w, h, d);
}

GrayFrame boxBlur(GrayFrame f, int r) {
  final w = f.width, h = f.height, out = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var s = 0, n = 0;
      for (var dy = -r; dy <= r; dy++) {
        for (var dx = -r; dx <= r; dx++) {
          final xx = x + dx, yy = y + dy;
          if (xx < 0 || yy < 0 || xx >= w || yy >= h) continue;
          s += f.data[yy * w + xx];
          n++;
        }
      }
      out[y * w + x] = s ~/ n;
    }
  }
  return GrayFrame(w, h, out);
}

GrayFrame shifted(GrayFrame f, int dy) {
  final out = Uint8List(f.width * f.height);
  for (var y = 0; y < f.height; y++) {
    for (var x = 0; x < f.width; x++) {
      out[y * f.width + x] = f.data[((y - dy) % f.height + f.height) % f.height * f.width + x];
    }
  }
  return GrayFrame(f.width, f.height, out);
}

GrayFrame flat(int v, {int w = 240, int h = 320}) => GrayFrame(w, h, Uint8List(w * h)..fillRange(0, w * h, v));

const guide = NRect(.075, .2, .85, .5);
TextLayout goodLayout() => TextLayout.from([const NRect(.2, .35, .6, .1)], guide, captureHeightPx: 1280)!;

FrameMetrics metrics({double mean = 120, double clipped = 0, double sharp = 5000, double? motion = 0, double? tilt = 0}) =>
    FrameMetrics(mean: mean, clipped: clipped, sharpness: sharp, motion: motion, edgeTilt: tilt);

CaptureIssue judge({
  FrameMetrics? m,
  double peak = 5000,
  double? gyro,
  double? roll,
  TextLayout? layout,
  bool noLayout = false,
}) =>
    judgeQuality(QualityInput(
      metrics: m ?? metrics(),
      sharpPeak: peak,
      gyroDegPerSec: gyro,
      rollDeg: roll,
      layout: noLayout ? null : (layout ?? goodLayout()),
    )).issue;

void main() {
  group('GrayFrame', () {
    test('rotates a sensor-landscape luma plane upright', () {
      // 4×2 source: left column dark, others bright.
      final src = Uint8List.fromList([0, 200, 200, 200, 0, 200, 200, 200]);
      final f = GrayFrame.fromLuma(src, width: 4, height: 2, rowStride: 4, rotation: 90, targetWidth: 2);
      expect(f.width, 2);
      expect(f.height, 4);
      // After a 90° clockwise turn the dark column becomes the top row.
      expect(f.data.sublist(0, 2), everyElement(lessThan(120)));
      expect(f.data.sublist(6, 8), everyElement(greaterThan(120)));
    });

    test('honours row stride padding', () {
      final src = Uint8List.fromList([10, 10, 99, 10, 10, 99]); // stride 3, width 2
      final f = GrayFrame.fromLuma(src, width: 2, height: 2, rowStride: 3, targetWidth: 2);
      expect(f.data, everyElement(10));
    });

    test('converts BGRA to luminance', () {
      final bgra = Uint8List.fromList([255, 255, 255, 255, 0, 0, 0, 255]); // white, black
      final f = GrayFrame.fromBgra(bgra, width: 2, height: 1, rowStride: 8, targetWidth: 2);
      expect(f.data[0], greaterThan(240));
      expect(f.data[1], lessThan(10));
    });
  });

  group('FrameAnalyzer', () {
    test('sharp text scores far above blurred text', () {
      final sharp = FrameAnalyzer().analyze(bars()).sharpness;
      final blurred = FrameAnalyzer().analyze(bars(blur: 4)).sharpness;
      expect(sharp, greaterThan(QualityThresholds.sharpGood));
      expect(blurred, lessThan(QualityThresholds.sharpBad));
    });

    test('measures brightness and washed-out highlights', () {
      final dark = FrameAnalyzer().analyze(flat(30));
      final white = FrameAnalyzer().analyze(flat(255));
      expect(dark.mean, closeTo(30, .5));
      expect(white.clipped, 1);
    });

    test('frame difference rises when the image moves', () {
      final a = FrameAnalyzer();
      expect(a.analyze(bars()).motion, isNull);
      expect(a.analyze(bars()).motion, 0);
      expect(a.analyze(shifted(bars(), 9)).motion, greaterThan(QualityThresholds.diffStrong));
    });

    test('estimates the rotation of text lines', () {
      expect(FrameAnalyzer().analyze(bars()).edgeTilt!.abs(), lessThan(1.5));
      expect(FrameAnalyzer().analyze(bars(deg: 12, blur: 1)).edgeTilt, closeTo(12, 3));
      expect(FrameAnalyzer().analyze(bars(deg: -9, blur: 1)).edgeTilt, closeTo(-9, 3));
    });

    test('a featureless frame has no tilt estimate', () {
      expect(FrameAnalyzer().analyze(flat(128)).edgeTilt, isNull);
    });
  });

  group('TextLayout', () {
    test('ignores text away from the guide box', () {
      expect(TextLayout.from([const NRect(.0, .9, .2, .05)], guide, captureHeightPx: 1280), isNull);
    });

    test('reports coverage and character height in capture pixels', () {
      final l = goodLayout();
      expect(l.coverage, closeTo(.06 / .425, 1e-6));
      expect(l.glyphPx, closeTo(128, 1e-6));
      expect(l.cutOff, isFalse);
      expect(l.tooClose, isFalse);
    });

    test('text touching the frame edge means the sign is cut off', () {
      final l = TextLayout.from([const NRect(0, .4, .5, .1)], guide, captureHeightPx: 1280)!;
      expect(l.cutOff, isTrue);
    });

    test('text larger than the guide box is too close', () {
      final l = TextLayout.from([const NRect(.02, .1, .96, .7)], guide, captureHeightPx: 1280)!;
      expect(l.tooClose, isTrue);
    });
  });

  group('judgeQuality priority (FR-CAM-08)', () {
    test('all good', () => expect(judge(), CaptureIssue.good));

    test('shaking wins over darkness and a small sign', () {
      expect(
        judge(gyro: 40, m: metrics(mean: 20), layout: TextLayout.from([const NRect(.45, .45, .05, .01)], guide, captureHeightPx: 1280)),
        CaptureIssue.shakeStrong,
      );
    });

    test('gyroscope levels: slight and strong', () {
      expect(judge(gyro: 5), CaptureIssue.good);
      expect(judge(gyro: 12), CaptureIssue.shakeSlight);
      expect(judge(gyro: 30), CaptureIssue.shakeStrong);
    });

    test('frame difference is used when there is no gyroscope', () {
      expect(judge(m: metrics(motion: 4)), CaptureIssue.shakeSlight);
      expect(judge(m: metrics(motion: 9)), CaptureIssue.shakeStrong);
      expect(judge(gyro: 2, m: metrics(motion: 9)), CaptureIssue.good, reason: 'gyroscope takes precedence');
    });

    test('light', () {
      expect(judge(m: metrics(mean: 40)), CaptureIssue.dark);
      expect(judge(m: metrics(mean: 230)), CaptureIssue.bright);
      expect(judge(m: metrics(clipped: .3)), CaptureIssue.bright);
    });

    test('no sign, then focus', () {
      expect(judge(noLayout: true), CaptureIssue.noSign);
      expect(judge(m: metrics(sharp: 100)), CaptureIssue.focus);
      expect(judge(m: metrics(sharp: 800), peak: 2000), CaptureIssue.good, reason: 'relative to recent peak');
      expect(judge(m: metrics(sharp: 400), peak: 8000), CaptureIssue.focus);
    });

    test('distance, cut-off, tilt, size', () {
      expect(judge(layout: TextLayout.from([const NRect(.02, .1, .96, .7)], guide, captureHeightPx: 1280)),
          CaptureIssue.tooClose);
      expect(judge(layout: TextLayout.from([const NRect(0, .4, .5, .1)], guide, captureHeightPx: 1280)),
          CaptureIssue.cutOff);
      expect(judge(roll: 9), CaptureIssue.tilt);
      expect(judge(roll: 5, m: metrics(tilt: 20)), CaptureIssue.good, reason: 'sensor roll takes precedence');
      expect(judge(m: metrics(tilt: 6)), CaptureIssue.tilt);
      expect(judge(layout: TextLayout.from([const NRect(.45, .45, .05, .03)], guide, captureHeightPx: 1280)),
          CaptureIssue.tooFar);
      expect(judge(layout: TextLayout.from([const NRect(.1, .3, .8, .2), const NRect(.1, .52, .8, .01), const NRect(.1, .55, .8, .01)], guide, captureHeightPx: 1280)),
          CaptureIssue.textSmall);
    });
  });

  group('GuidanceFilter', () {
    final t0 = DateTime(2026, 10, 7, 12);
    DateTime at(int ms) => t0.add(Duration(milliseconds: ms));

    test('a new message needs two frames, good needs three', () {
      final f = GuidanceFilter();
      f.update(CaptureIssue.focus, at(0));
      expect(f.shown, isNull);
      f.update(CaptureIssue.focus, at(200));
      expect(f.shown, CaptureIssue.focus);
      f.update(CaptureIssue.good, at(400));
      f.update(CaptureIssue.good, at(600));
      expect(f.shown, CaptureIssue.focus);
      f.update(CaptureIssue.good, at(800));
      expect(f.shown, CaptureIssue.good);
    });

    test('a fixed problem shows a short confirmation', () {
      final f = GuidanceFilter();
      for (final ms in [0, 200]) {
        f.update(CaptureIssue.focus, at(ms));
      }
      for (final ms in [400, 600, 800]) {
        f.update(CaptureIssue.good, at(ms));
      }
      expect(f.confirmation(at(900)), '✓ In focus');
      expect(f.confirmation(at(1700)), isNull);
    });

    test('ready after one second of good frames, reset on a problem', () {
      final f = GuidanceFilter();
      for (var ms = 0; ms <= 1400; ms += 200) {
        f.update(CaptureIssue.good, at(ms));
      }
      expect(f.ready, isTrue);
      f.update(CaptureIssue.shakeStrong, at(1600));
      f.update(CaptureIssue.shakeStrong, at(1800));
      expect(f.ready, isFalse);
    });
  });

  group('MotionMonitor', () {
    test('roll from gravity, either axis sign', () {
      expect(MotionMonitor.rollFromGravity(0, 9.8, 0), closeTo(0, 1e-9));
      expect(MotionMonitor.rollFromGravity(0, -9.8, 0)!.abs(), closeTo(0, 1e-9));
      expect(MotionMonitor.rollFromGravity(9.8 * sin(10 * pi / 180), 9.8 * cos(10 * pi / 180), 0), closeTo(10, 1e-6));
      expect(MotionMonitor.rollFromGravity(0, 1, 9.7), isNull, reason: 'phone lying flat');
    });

    test('smooths the rotation rate and expires stale readings', () {
      var now = DateTime(2026);
      final m = MotionMonitor(clock: () => now);
      expect(m.rotationRate, isNull);
      for (var i = 0; i < 20; i++) {
        m.addRotation([0, 0, 30 * pi / 180]);
      }
      expect(m.rotationRate, closeTo(30, .1));
      expect(m.takePeak(), closeTo(30, 1e-6));
      now = now.add(const Duration(seconds: 1));
      expect(m.rotationRate, isNull);
    });
  });
}
