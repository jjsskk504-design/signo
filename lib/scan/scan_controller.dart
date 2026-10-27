import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show decodeImageFromList;
import 'package:flutter/services.dart';
import 'package:google_mlkit_language_id/google_mlkit_language_id.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;
import 'package:sensors_plus/sensors_plus.dart';

import 'motion_monitor.dart';
import 'quality/capture_quality.dart';
import 'quality/frame_analyzer.dart';
import 'quality/gray_frame.dart';
import 'quality/text_layout.dart';
import 'region.dart';
import 'sign_language.dart';

enum ScanStatus { starting, ready, noCamera, denied, error }

/// One recognized line of text in a captured photo, in any language.
class RecognizedLine {
  const RecognizedLine(this.text, this.box, {this.lang, this.langGuessed = false});

  final String text;

  /// Normalized box in the upright photo.
  final NRect box;

  /// BCP-47 language code, or null for numbers and unknown languages.
  final String? lang;

  /// True when the language is a fallback guess (language ID was unsure).
  final bool langGuessed;

  bool get isKorean => lang == 'ko';

  RecognizedLine withLang(String? lang) => RecognizedLine(text, box, lang: lang);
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

/// Drives the camera screen: preview, live quality checks, OCR and capture
/// (FR-CAM-01~12, FR-OCR-01~03).
///
/// Every 200 ms a 240 px grayscale copy of the latest frame is analyzed;
/// every 700 ms ML Kit reads text from the frame to locate the sign. The
/// live pass uses one recognizer at a time and moves on to the next script
/// when it finds nothing, so Japanese and Chinese signs are located too.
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
  final _recognizers = <OcrScript, TextRecognizer>{};
  final _langId = LanguageIdentifier(confidenceThreshold: .5);
  OcrScript _liveScript = OcrScript.korean;

  static const _mlkitScript = {
    OcrScript.korean: TextRecognitionScript.korean,
    OcrScript.japanese: TextRecognitionScript.japanese,
    OcrScript.chinese: TextRecognitionScript.chinese,
  };

  TextRecognizer _recognizer(OcrScript s) => _recognizers[s] ??= TextRecognizer(script: _mlkitScript[s]!);
  final filter = GuidanceFilter();

  QualityVerdict? verdict;
  FrameMetrics? metrics;
  TextLayout? layout;
  bool torchOn = false;
  bool torchSupported = true;

  /// The camera in use (back first), and whether there is another to turn to.
  CameraLensDirection lens = CameraLensDirection.back;
  bool canSwitch = false;

  /// The zoom the camera allows, and the zoom now.
  double minZoom = 1, maxZoom = 1, zoom = 1;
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
    released = false;
    try {
      final cams = await availableCameras();
      // The screen closed while the cameras were looked up: [dispose] had no
      // camera to let go yet, so open none (it would stay open unused).
      if (_disposed) return;
      if (cams.isEmpty) {
        _set(ScanStatus.noCamera);
        return;
      }
      canSwitch = cams.map((c) => c.lensDirection).toSet().length > 1;
      final cam = cams.firstWhere((c) => c.lensDirection == lens, orElse: () => cams.first);
      lens = cam.lensDirection;
      final c = CameraController(
        cam,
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
      try {
        minZoom = await c.getMinZoomLevel();
        maxZoom = await c.getMaxZoomLevel();
      } catch (_) {
        minZoom = maxZoom = 1;
      }
      zoom = 1.0.clamp(minZoom, maxZoom);
      _rotation = cam.sensorOrientation; // portrait-locked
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
      final script = _liveScript;
      final res = await _recognizer(script).processImage(input);
      final lines = [
        for (final b in res.blocks)
          for (final l in b.lines)
            if (ScriptCounts.of(l.text).nativeFor(script) > 0)
              NRect(l.boundingBox.left / uw, l.boundingBox.top / uh, l.boundingBox.width / uw, l.boundingBox.height / uh),
      ];
      if (lines.isEmpty) _liveScript = OcrScript.values[(script.index + 1) % OcrScript.values.length];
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

  /// Turns to the other camera (front or back) and starts it.
  Future<void> switchCamera() async {
    if (busy || !canSwitch || _disposed) return;
    busy = true;
    notifyListeners();
    await _stopStream();
    motion.stop();
    final old = camera;
    camera = null;
    _set(ScanStatus.starting);
    await old?.dispose();
    lens = lens == CameraLensDirection.back ? CameraLensDirection.front : CameraLensDirection.back;
    torchOn = false;
    busy = false;
    if (!_disposed) await start();
  }

  /// Zooms to [level], within what the camera allows.
  Future<void> setZoom(double level) async {
    final c = camera;
    if (c == null) return;
    zoom = level.clamp(minZoom, maxZoom);
    try {
      await c.setZoomLevel(zoom);
    } catch (_) {}
    notifyListeners();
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
      final lines = await _readPhoto(file.path, size);
      return CaptureResult(path: file.path, size: size, lines: lines, mayBeBlurry: shaky);
    } catch (e) {
      errorText = '$e';
      return null;
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// Reads a photo chosen from the gallery the same way as a capture, so
  /// every line in it can be tapped and translated. Null when it can't be
  /// opened.
  Future<CaptureResult?> readFile(String path) async {
    if (busy) return null;
    busy = true;
    notifyListeners();
    try {
      final decoded = await decodeImageFromList(await File(path).readAsBytes());
      final size = Size(decoded.width.toDouble(), decoded.height.toDouble());
      decoded.dispose();
      final lines = await _readPhoto(path, size);
      return CaptureResult(path: path, size: size, lines: lines, mayBeBlurry: false);
    } catch (e) {
      errorText = '$e';
      return null;
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// Reads only [box] (0–1 of the upright photo at [path]): that part is cut
  /// out (enlarged when small, as small text reads better large) and read
  /// like a whole photo; the lines found are given in the whole photo's
  /// terms. Text outside the box is never read.
  Future<List<RecognizedLine>> readRegion(String path, NRect box) async {
    final crop = await compute(cropForReading, (await File(path).readAsBytes(), box));
    final file = File('${Directory.systemTemp.path}/signo-region-${DateTime.now().microsecondsSinceEpoch}.jpg');
    await file.writeAsBytes(crop.jpeg);
    try {
      final lines = await _readPhoto(file.path, crop.size);
      return [for (final l in lines) RecognizedLine(l.text, toPhoto(l.box, box), lang: l.lang, langGuessed: l.langGuessed)];
    } finally {
      try {
        await file.delete();
      } catch (_) {}
    }
  }

  /// Reads the photo with every script's recognizer, keeps the best reading
  /// of each line and works out its language (FR-OCR-12).
  Future<List<RecognizedLine>> _readPhoto(String path, Size size) async {
    final input = InputImage.fromFilePath(path);
    final candidates = <OcrLine>[];
    for (final script in OcrScript.values) {
      try {
        final res = await _recognizer(script).processImage(input);
        for (final b in res.blocks) {
          for (final l in b.lines) {
            candidates.add(OcrLine(
              l.text.trim(),
              NRect(l.boundingBox.left / size.width, l.boundingBox.top / size.height,
                  l.boundingBox.width / size.width, l.boundingBox.height / size.height),
              script,
            ));
          }
        }
      } catch (e) {
        debugPrint('OCR (${script.name}) failed: $e');
      }
    }
    final merged = mergeOcr(candidates);
    final hasKana = merged.any((l) => ScriptCounts.of(l.text).kana > 0);
    final out = <RecognizedLine>[];
    final unknown = <int>[];
    for (final l in merged) {
      final byScript = languageFromScript(l.text, photoHasKana: hasKana);
      if (byScript != null || ScriptCounts.of(l.text).letters == 0) {
        out.add(RecognizedLine(l.text, l.box, lang: byScript));
        continue;
      }
      out.add(RecognizedLine(l.text, l.box, lang: await _identify(l.text)));
      if (out.last.lang == null) unknown.add(out.length - 1);
    }
    // Short lines ("EXIT") are hard to identify; try them together.
    if (unknown.isNotEmpty) {
      final joined = unknown.map((i) => out[i].text).join('. ');
      final lang = await _identify(joined);
      for (final i in unknown) {
        final latin = ScriptCounts.of(out[i].text).latin > 0;
        out[i] = lang != null
            ? out[i].withLang(lang)
            : RecognizedLine(out[i].text, out[i].box, lang: latin ? 'en' : null, langGuessed: latin);
      }
    }
    return out;
  }

  Future<String?> _identify(String text) async {
    try {
      return normalizeIdentified(await _langId.identifyLanguage(text));
    } catch (e) {
      debugPrint('Language ID failed: $e');
      return null;
    }
  }

  /// Whether [release] let the camera go; [start] takes it again.
  bool released = false;

  /// Lets the camera go while the app is in the background (FR-CAM-12).
  /// The screen shows the starting state until [start] runs again.
  Future<void> release() async {
    final c = camera;
    if (_disposed || c == null) return;
    released = true;
    motion.stop();
    await _stopStream();
    camera = null;
    _set(ScanStatus.starting);
    await c.dispose();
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
    for (final r in _recognizers.values) {
      r.close();
    }
    _langId.close();
    super.dispose();
  }
}

/// [box] (0–1) of the photo in [input], turned upright, cut out and enlarged
/// to at least [minSide] on its long side (at most 3×), as a JPEG to read.
/// Runs on another isolate.
({Uint8List jpeg, Size size}) cropForReading((Uint8List, NRect) input, {int minSide = 1200}) {
  final (bytes, box) = input;
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw const FormatException('Could not open the photo');
  final photo = img.bakeOrientation(decoded);
  final r = pixelRect(box, Size(photo.width.toDouble(), photo.height.toDouble()));
  var part = img.copyCrop(photo, x: r.left.toInt(), y: r.top.toInt(), width: r.width.toInt(), height: r.height.toInt());
  final longest = max(part.width, part.height);
  if (longest < minSide) {
    final k = min(3.0, minSide / longest);
    part = img.copyResize(part, width: (part.width * k).round(), height: (part.height * k).round(), interpolation: img.Interpolation.cubic);
  }
  return (jpeg: Uint8List.fromList(img.encodeJpg(part, quality: 92)), size: Size(part.width.toDouble(), part.height.toDouble()));
}
