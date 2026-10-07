import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show decodeImageFromList;
import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:sensors_plus/sensors_plus.dart';

import 'motion_monitor.dart';
import 'quality/capture_quality.dart';
import 'quality/frame_analyzer.dart';
import 'quality/gray_frame.dart';
import 'quality/text_layout.dart';

enum ScanStatus { starting, ready, noCamera, denied, error }

/// One recognized line of Korean text in a captured photo.
class RecognizedLine {
  const RecognizedLine(this.text, this.box);

  final String text;

  /// Normalized box in the upright photo.
  final NRect box;
}

class CaptureResult {
  const CaptureResult({
    required this.path,
    required this.size,
    required this.lines,
    required this.mayBeBlurry,
  });

  final String path;
  final Size size;
  final List<RecognizedLine> lines;
  final bool mayBeBlurry;
}

final _hangul = RegExp(r'[가-힣]');

/// Drives the camera screen: preview, live quality checks, OCR and capture
/// (FR-CAM-01~12, FR-OCR-01~03).
///
/// Every 200 ms a 240 px grayscale copy of the latest frame is analyzed;
/// every 700 ms ML Kit reads Korean text from the frame to locate the sign.
class ScanController extends ChangeNotifier {
  ScanController();

  static const analyzeEvery = Duration(milliseconds: 200);
  static const ocrEvery = Duration(milliseconds: 700);
  static const ocrStale = Duration(milliseconds: 1500);

  CameraController? camera;
  ScanStatus status = ScanStatus.starting;
  String? errorText;

  final motion = MotionMonitor();
  final _analyzer = FrameAnalyzer();
  final _recognizer = TextRecognizer(script: TextRecognitionScript.korean);
  final filter = GuidanceFilter();

  QualityVerdict? verdict;
  FrameMetrics? metrics;
  TextLayout? layout;
  bool torchOn = false;
  bool torchSupported = true;
  bool busy = false;
  bool autoCapture = false; // FR-CAM-11: structure only, off by default

  int _rotation = 0;
  double _sharpPeak = 0;
  DateTime _lastAnalysis = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastOcr = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime? _layoutAt;
  bool _ocrBusy = false;
  bool _streaming = false;
  bool _disposed = false;
  CameraImage? _latest;

  bool get focusPointSupported => camera?.value.focusPointSupported ?? false;

  Future<void> start() async {
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) {
        _set(ScanStatus.noCamera);
        return;
      }
      final back = cams.firstWhere((c) => c.lensDirection == CameraLensDirection.back, orElse: () => cams.first);
      final c = CameraController(
        back,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid ? ImageFormatGroup.nv21 : ImageFormatGroup.bgra8888,
      );
      camera = c;
      await c.initialize();
      if (_disposed) return;
      await c.lockCaptureOrientation(DeviceOrientation.portraitUp);
      try {
        await c.setFocusMode(FocusMode.auto);
      } catch (_) {}
      _rotation = back.sensorOrientation; // portrait-locked back camera
      motion.start(
        gyro: gyroscopeEventStream(samplingPeriod: SensorInterval.gameInterval).map((e) => [e.x, e.y, e.z]),
        accelerometer: accelerometerEventStream(samplingPeriod: SensorInterval.uiInterval).map((e) => [e.x, e.y, e.z]),
      );
      await _startStream();
      _set(ScanStatus.ready);
    } on CameraException catch (e) {
      final denied = e.code.contains('AccessDenied') || e.code.contains('Restricted');
      errorText = e.description;
      _set(denied ? ScanStatus.denied : ScanStatus.error);
    } catch (e) {
      errorText = '$e';
      _set(ScanStatus.error);
    }
  }

  Future<void> _startStream() async {
    final c = camera;
    if (c == null || _streaming) return;
    _analyzer.reset();
    filter.reset();
    _sharpPeak = 0;
    await c.startImageStream(_onFrame);
    _streaming = true;
  }

  Future<void> _stopStream() async {
    final c = camera;
    if (c == null || !_streaming) return;
    _streaming = false;
    try {
      await c.stopImageStream();
    } catch (_) {}
  }

  /// Called for every preview frame; only every [analyzeEvery] does work.
  void _onFrame(CameraImage img) {
    _latest = img;
    final now = DateTime.now();
    if (busy || now.difference(_lastAnalysis) < analyzeEvery) return;
    _lastAnalysis = now;

    final frame = _toGray(img);
    if (frame == null) return;
    if (_layoutAt != null && now.difference(_layoutAt!) > ocrStale) layout = null;
    final m = _analyzer.analyze(frame, signRegion: layout?.region);
    _sharpPeak = max(m.sharpness, _sharpPeak * .97);
    metrics = m;
    verdict = judgeQuality(QualityInput(
      metrics: m,
      sharpPeak: _sharpPeak,
      gyroDegPerSec: motion.rotationRate,
      rollDeg: motion.roll,
      layout: layout,
    ));
    filter.update(verdict!.issue, now);
    if (filter.ready && autoCapture) unawaited(capture());

    if (!_ocrBusy && now.difference(_lastOcr) >= ocrEvery) {
      _lastOcr = now;
      unawaited(_readText(img, frame));
    }
    notifyListeners();
  }

  GrayFrame? _toGray(CameraImage img) {
    final p = img.planes.first;
    try {
      return Platform.isAndroid
          ? GrayFrame.fromLuma(p.bytes, width: img.width, height: img.height, rowStride: p.bytesPerRow, rotation: _rotation)
          : GrayFrame.fromBgra(p.bytes, width: img.width, height: img.height, rowStride: p.bytesPerRow, rotation: _rotation);
    } catch (_) {
      return null;
    }
  }

  InputImage? _inputImage(CameraImage img) {
    final format = InputImageFormatValue.fromRawValue(img.format.raw as int);
    final rotation = InputImageRotationValue.fromRawValue(_rotation);
    if (format == null || rotation == null || img.planes.length != 1) return null;
    final p = img.planes.first;
    return InputImage.fromBytes(
      bytes: p.bytes,
      metadata: InputImageMetadata(
        size: Size(img.width.toDouble(), img.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: p.bytesPerRow,
      ),
    );
  }

  Future<void> _readText(CameraImage img, GrayFrame frame) async {
    final input = _inputImage(img);
    if (input == null) return;
    _ocrBusy = true;
    try {
      final quarter = (_rotation ~/ 90).isOdd;
      final uw = (quarter ? img.height : img.width).toDouble();
      final uh = (quarter ? img.width : img.height).toDouble();
      final res = await _recognizer.processImage(input);
      final lines = [
        for (final b in res.blocks)
          for (final l in b.lines)
            if (_hangul.hasMatch(l.text))
              NRect(l.boundingBox.left / uw, l.boundingBox.top / uh, l.boundingBox.width / uw, l.boundingBox.height / uh),
      ];
      layout = TextLayout.from(lines, guideBox(uw, uh), captureHeightPx: uh);
      _layoutAt = DateTime.now();
    } catch (_) {
      // OCR failures leave the last layout to expire on its own.
    } finally {
      _ocrBusy = false;
    }
  }

  /// FR-CAM-02: tap to focus where the camera supports focus points.
  Future<void> focusAt(Offset normalized) async {
    final c = camera;
    if (c == null || !focusPointSupported) return;
    try {
      await c.setFocusPoint(normalized);
      if (c.value.exposurePointSupported) await c.setExposurePoint(normalized);
      _sharpPeak = 0;
    } catch (_) {}
  }

  Future<void> toggleTorch() async {
    final c = camera;
    if (c == null) return;
    try {
      await c.setFlashMode(torchOn ? FlashMode.off : FlashMode.torch);
      torchOn = !torchOn;
    } catch (_) {
      torchSupported = false;
      torchOn = false;
    }
    notifyListeners();
  }

  /// FR-CAM-09/10: always captures; re-checks motion for ~0.25 s first and
  /// flags the photo when the phone moved hard at that moment.
  Future<CaptureResult?> capture() async {
    final c = camera;
    if (c == null || busy) return null;
    busy = true;
    notifyListeners();
    try {
      final shaky = await _motionNow(const Duration(milliseconds: 240));
      await _stopStream();
      if (torchOn) {
        try {
          await c.setFlashMode(FlashMode.torch);
        } catch (_) {}
      }
      final file = await c.takePicture();
      final bytes = await File(file.path).readAsBytes();
      final decoded = await decodeImageFromList(bytes);
      final size = Size(decoded.width.toDouble(), decoded.height.toDouble());
      decoded.dispose();
      final res = await _recognizer.processImage(InputImage.fromFilePath(file.path));
      final lines = [
        for (final b in res.blocks)
          for (final l in b.lines)
            if (_hangul.hasMatch(l.text))
              RecognizedLine(
                l.text.trim(),
                NRect(l.boundingBox.left / size.width, l.boundingBox.top / size.height,
                    l.boundingBox.width / size.width, l.boundingBox.height / size.height),
              ),
      ];
      return CaptureResult(path: file.path, size: size, lines: lines, mayBeBlurry: shaky);
    } catch (e) {
      errorText = '$e';
      return null;
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// Restarts the preview checks after returning from a capture.
  Future<void> resume() async {
    if (_disposed || camera == null) return;
    await _startStream();
    notifyListeners();
  }

  Future<bool> _motionNow(Duration window) async {
    if (motion.rotationRate != null) {
      motion.takePeak();
      await Future<void>.delayed(window);
      return motion.takePeak() >= QualityThresholds.gyroStrong * 1.2;
    }
    // Without a gyroscope compare the next two preview frames.
    var worst = 0.0;
    final analyzer = FrameAnalyzer();
    for (var i = 0; i < 3; i++) {
      final img = _latest;
      final f = img == null ? null : _toGray(img);
      if (f != null) worst = max(worst, analyzer.analyze(f).motion ?? 0);
      await Future<void>.delayed(window ~/ 2);
    }
    return worst >= QualityThresholds.diffStrong;
  }

  void _set(ScanStatus s) {
    status = s;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    motion.stop();
    final c = camera;
    camera = null;
    if (_streaming) {
      _streaming = false;
      c?.stopImageStream().catchError((_) {});
    }
    c?.dispose();
    _recognizer.close();
    super.dispose();
  }
}
