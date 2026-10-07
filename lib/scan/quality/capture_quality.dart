import 'frame_analyzer.dart';
import 'text_layout.dart';

/// The one guidance message shown on the camera (UI spec SCR-06 ④), in
/// priority order: the first problem found wins (FR-CAM-08).
enum CaptureIssue {
  shakeStrong,
  shakeSlight,
  dark,
  bright,
  noSign,
  focus,
  tooClose,
  cutOff,
  tilt,
  tooFar,
  textSmall,
  good,
}

enum GuidanceLevel { good, warn, bad }

extension CaptureIssueText on CaptureIssue {
  GuidanceLevel get level => switch (this) {
        CaptureIssue.good => GuidanceLevel.good,
        CaptureIssue.shakeStrong => GuidanceLevel.bad,
        _ => GuidanceLevel.warn,
      };

  String get message => switch (this) {
        CaptureIssue.shakeStrong => "It's shaking",
        CaptureIssue.shakeSlight => 'Hold a little steadier',
        CaptureIssue.dark => 'A bit dark',
        CaptureIssue.bright => 'Too much light',
        CaptureIssue.noSign => 'Fit the sign in the box',
        CaptureIssue.focus => 'Focus on the sign',
        CaptureIssue.tooClose => 'Move back a little',
        CaptureIssue.cutOff => 'Show the whole sign',
        CaptureIssue.tilt => 'Hold your phone straighter',
        CaptureIssue.tooFar => 'Move a little closer',
        CaptureIssue.textSmall => 'Text is too small',
        CaptureIssue.good => 'Good to shoot',
      };

  String? get detail => switch (this) {
        CaptureIssue.shakeStrong => 'Hold your phone steady for a moment',
        CaptureIssue.dark => 'Turn on a light or move somewhere brighter',
        CaptureIssue.bright => 'The text may wash out',
        CaptureIssue.focus => 'Tap the sign to focus',
        CaptureIssue.textSmall => 'Move a little closer',
        _ => null,
      };

  /// Shown briefly when this problem gets fixed.
  String? get resolvedMessage => switch (this) {
        CaptureIssue.focus => '✓ In focus',
        CaptureIssue.cutOff => '✓ The sign is clear',
        CaptureIssue.tooFar || CaptureIssue.textSmall => '✓ Text size is good',
        _ => null,
      };
}

/// Thresholds calibrated on 240 px wide frames (same values as the web
/// prototype; tune on devices).
class QualityThresholds {
  const QualityThresholds();

  static const gyroSlight = 8.0, gyroStrong = 25.0; // deg/s
  static const diffSlight = 2.6, diffStrong = 7.0; // mean abs frame difference
  static const dark = 60.0, bright = 200.0, clipped = .15;
  static const sharpGood = 1500.0, sharpBad = 300.0, sharpRelative = .25;
  static const tiltSensor = 7.0, tiltImage = 4.5, level = 2.5; // degrees
  static const minCoverage = .07;
  static const minGlyphPx = 18.0;
}

/// Everything the judge looks at for one frame.
class QualityInput {
  const QualityInput({
    required this.metrics,
    required this.sharpPeak,
    this.gyroDegPerSec,
    this.rollDeg,
    this.layout,
  });

  final FrameMetrics metrics;

  /// Recent sharpest frame, for the relative focus test.
  final double sharpPeak;

  /// Rotation rate from the gyroscope, or null when it is not reporting.
  final double? gyroDegPerSec;

  /// Roll from the gravity sensor, or null when unknown.
  final double? rollDeg;

  /// Recognized text near the guide box, or null when none was found.
  final TextLayout? layout;
}

class QualityVerdict {
  const QualityVerdict(this.issue, {this.shakeLevel, this.tilt, this.tiltFromSensor = false});

  final CaptureIssue issue;
  final int? shakeLevel;
  final double? tilt;
  final bool tiltFromSensor;
}

/// Pure decision for one frame (FR-CAM-01~08).
QualityVerdict judgeQuality(QualityInput q) {
  final m = q.metrics;

  int? shake;
  final gyro = q.gyroDegPerSec;
  if (gyro != null) {
    shake = gyro >= QualityThresholds.gyroStrong ? 2 : (gyro >= QualityThresholds.gyroSlight ? 1 : 0);
  } else if (m.motion != null) {
    shake = m.motion! >= QualityThresholds.diffStrong ? 2 : (m.motion! >= QualityThresholds.diffSlight ? 1 : 0);
  }

  final focused = m.sharpness >= QualityThresholds.sharpGood ||
      (m.sharpness >= QualityThresholds.sharpBad && m.sharpness >= QualityThresholds.sharpRelative * q.sharpPeak);

  final tiltFromSensor = q.rollDeg != null;
  final tilt = q.rollDeg ?? m.edgeTilt;
  final tiltLimit = tiltFromSensor ? QualityThresholds.tiltSensor : QualityThresholds.tiltImage;

  final layout = q.layout;
  final CaptureIssue issue;
  if (shake == 2) {
    issue = CaptureIssue.shakeStrong;
  } else if (shake == 1) {
    issue = CaptureIssue.shakeSlight;
  } else if (m.mean < QualityThresholds.dark) {
    issue = CaptureIssue.dark;
  } else if (m.clipped > QualityThresholds.clipped || m.mean > QualityThresholds.bright) {
    issue = CaptureIssue.bright;
  } else if (layout == null) {
    issue = CaptureIssue.noSign;
  } else if (!focused) {
    issue = CaptureIssue.focus;
  } else if (layout.tooClose) {
    issue = CaptureIssue.tooClose;
  } else if (layout.cutOff) {
    issue = CaptureIssue.cutOff;
  } else if (tilt != null && tilt.abs() > tiltLimit) {
    issue = CaptureIssue.tilt;
  } else if (layout.coverage < QualityThresholds.minCoverage) {
    issue = CaptureIssue.tooFar;
  } else if (layout.glyphPx < QualityThresholds.minGlyphPx) {
    issue = CaptureIssue.textSmall;
  } else {
    issue = CaptureIssue.good;
  }
  return QualityVerdict(issue, shakeLevel: shake, tilt: tilt, tiltFromSensor: tiltFromSensor);
}

/// Steadies what the user sees: a new message needs 2 matching frames (3 for
/// "good"), fixed problems get a short ✓ confirmation, and a "ready" flag is
/// raised after 1 s of good frames for a future auto-capture (FR-CAM-11).
class GuidanceFilter {
  GuidanceFilter({this.confirmFor = const Duration(milliseconds: 800), this.readyAfter = const Duration(seconds: 1)});

  final Duration confirmFor;
  final Duration readyAfter;

  CaptureIssue? _candidate;
  int _count = 0;
  CaptureIssue? shown;
  String? _confirmation;
  DateTime? _confirmUntil;
  DateTime? _goodSince;

  bool ready = false;

  static const _quiet = {
    CaptureIssue.shakeStrong,
    CaptureIssue.shakeSlight,
    CaptureIssue.dark,
    CaptureIssue.bright,
    CaptureIssue.noSign,
  };

  void update(CaptureIssue issue, DateTime now) {
    if (issue == _candidate) {
      _count++;
    } else {
      _candidate = issue;
      _count = 1;
    }
    final need = issue == CaptureIssue.good ? 3 : 2;
    if (_count >= need && issue != shown) {
      final prev = shown;
      shown = issue;
      final resolved = prev?.resolvedMessage;
      if (resolved != null && !_quiet.contains(issue)) {
        _confirmation = resolved;
        _confirmUntil = now.add(confirmFor);
      }
    }
    if (shown == CaptureIssue.good) {
      _goodSince ??= now;
      ready = now.difference(_goodSince!) >= readyAfter;
    } else {
      _goodSince = null;
      ready = false;
    }
  }

  /// The ✓ message to show instead of the current one, if any.
  String? confirmation(DateTime now) =>
      _confirmUntil != null && now.isBefore(_confirmUntil!) ? _confirmation : null;

  void reset() {
    _candidate = null;
    _count = 0;
    shown = null;
    _confirmUntil = null;
    _goodSince = null;
    ready = false;
  }
}
