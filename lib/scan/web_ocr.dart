import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';
import 'dart:ui' show Rect, Size;

import 'package:web/web.dart' as web;

import 'ocr_words.dart';
import 'quality/frame_analyzer.dart' show NRect;
import 'region.dart';

/// Text found in a photo by [WebOcr].
class WebOcrLine {
  const WebOcrLine(this.text, this.box);

  final String text;

  /// Normalized box in the photo.
  final NRect box;
}

/// A photo made ready for reading, and the text read from it.
class WebOcrResult {
  const WebOcrResult(this.bytes, this.size, this.lines);

  /// The photo as read: upright, [WebOcr.side] pixels on its long side.
  final Uint8List bytes;
  final Size size;
  final List<WebOcrLine> lines;
}

/// Reads Korean and English text in the browser with Tesseract.js, for the
/// web build where ML Kit is not available. The library and its Korean data
/// (a few MB) come from a CDN the first time, then from the browser cache.
///
/// Tesseract is made for printed pages and is unsteady on sign photos: the
/// same sign reads differently in colour and in grey. So every photo is read
/// twice, as taken and in high-contrast grey, and the surer reading of each
/// line is kept ([mergePasses]).
class WebOcr {
  WebOcr._();
  static final instance = WebOcr._();

  static const _script = 'https://cdn.jsdelivr.net/npm/tesseract.js@5.1.1/dist/tesseract.min.js';

  /// Photos are read at this size on their long side: phone photos are
  /// scaled down (12 MP reads slowly without reading better) and small
  /// ones up, at most twice (sign letters read best when they are large).
  static const side = 2400;

  Future<_Worker>? _worker;

  Future<_Worker> _start() => _worker ??= _create();

  Future<_Worker> _create() async {
    try {
      if (_tesseract == null) await _load(_script);
      final tesseract = _tesseract;
      if (tesseract == null) throw StateError('Tesseract.js did not load');
      // A page that may not fetch from the CDN (a claude.ai Artifact) says
      // where its own copy of the language data is.
      final config = _config;
      final worker = config == null
          ? await tesseract.createWorker('kor+eng'.toJS).toDart
          : await tesseract.createWorker(config.langs.toJS, 1.toJS, {'langPath': config.langPath}.jsify()! as JSObject).toDart;
      // Sparse text: signs are scattered words, not a page of paragraphs.
      await worker.setParameters({'tessedit_pageseg_mode': '11'}.jsify()! as JSObject).toDart;
      return worker;
    } catch (_) {
      // Offline or blocked: try again with the next photo.
      _worker = null;
      rethrow;
    }
  }

  /// Starts downloading the reader before a photo is taken.
  void warmUp() => unawaited(_start().then((_) {}, onError: (Object _) {}));

  /// Turns [photo] (any image the browser can open) upright and to [side],
  /// then reads the text in it.
  Future<WebOcrResult> read(Uint8List photo) async {
    final prepared = await _prepare(photo);
    return WebOcrResult(prepared.bytes, prepared.size, await _readPasses(prepared.colour, prepared.grey, prepared.size));
  }

  /// Turns [photo] upright and to [side] for analysis, without reading it:
  /// the learner chooses the area to read ([readRegion]).
  Future<WebOcrResult> prepare(Uint8List photo) async {
    final prepared = await _prepare(photo);
    return WebOcrResult(prepared.bytes, prepared.size, const []);
  }

  /// Reads only [box] (0–1 of [photo], a photo from [prepare]): that part is
  /// cut out and enlarged (small text reads better large), and the lines
  /// found are given in the whole photo's terms. Text outside the box is
  /// never read.
  Future<List<WebOcrLine>> readRegion(Uint8List photo, NRect box) async {
    final prepared = await _prepare(photo, crop: box, maxUp: 4);
    final lines = await _readPasses(prepared.colour, prepared.grey, prepared.size);
    return [for (final l in lines) WebOcrLine(l.text, toPhoto(l.box, box))];
  }

  Future<List<WebOcrLine>> _readPasses(web.Blob colour, web.Blob grey, Size size) async {
    final worker = await _start();
    final lines = <ReadLine>[];
    for (final pass in [colour, grey]) {
      final result = await worker.recognize(pass).toDart;
      lines.addAll(_lines(result.data, size));
    }
    return [for (final l in mergePasses(lines)) WebOcrLine(l.text, l.box)];
  }

  /// The lines of one pass, with junk words left out.
  static Iterable<ReadLine> _lines(_Data data, Size size) sync* {
    for (final line in _linesOf(data)) {
      final words = [
        for (final word in line.words.toDart)
          if (keepWord(cleanWord(word.text), word.confidence)) word,
      ];
      final text = joinWords([for (final word in words) cleanWord(word.text)]);
      if (!keepLine(text)) continue;
      var x0 = size.width, y0 = size.height, x1 = 0.0, y1 = 0.0, sure = 0.0;
      for (final word in words) {
        final b = word.bbox;
        x0 = x0 < b.x0 ? x0 : b.x0;
        y0 = y0 < b.y0 ? y0 : b.y0;
        x1 = x1 > b.x1 ? x1 : b.x1;
        y1 = y1 > b.y1 ? y1 : b.y1;
        sure += word.confidence;
      }
      final w = size.width, h = size.height;
      yield ReadLine(text, NRect(x0 / w, y0 / h, (x1 - x0) / w, (y1 - y0) / h), sure / words.length);
    }
  }

  static Iterable<_Line> _linesOf(_Data data) sync* {
    final lines = data.lines;
    if (lines != null) {
      yield* lines.toDart;
      return;
    }
    for (final block in data.blocks?.toDart ?? const <_Block>[]) {
      for (final paragraph in block.paragraphs.toDart) {
        yield* paragraph.lines.toDart;
      }
    }
  }

  /// Draws the photo upright (the browser applies its EXIF rotation) at
  /// [side]: as a JPEG to show and read, and in high-contrast grey to read.
  /// With [crop], only that part (0–1 of the photo), enlarged at most
  /// [maxUp] times.
  static Future<({Uint8List bytes, web.Blob colour, web.Blob grey, Size size})> _prepare(Uint8List photo,
      {NRect? crop, double maxUp = 2}) async {
    final bitmap = await web.window.createImageBitmap(web.Blob([photo.toJS].toJS)).toDart;
    final from = crop == null
        ? Rect.fromLTWH(0, 0, bitmap.width.toDouble(), bitmap.height.toDouble())
        : pixelRect(crop, Size(bitmap.width.toDouble(), bitmap.height.toDouble()));
    final longest = from.width > from.height ? from.width : from.height;
    final scale = (side / longest).clamp(0.0, maxUp);
    final w = (from.width * scale).round().clamp(1, 1 << 14), h = (from.height * scale).round().clamp(1, 1 << 14);
    final canvas = web.HTMLCanvasElement()
      ..width = w
      ..height = h;
    final ctx = canvas.getContext('2d')! as web.CanvasRenderingContext2D;
    ctx.drawImage(bitmap, from.left, from.top, from.width, from.height, 0, 0, w, h);
    bitmap.close();
    final colour = await _jpeg(canvas);

    final image = ctx.getImageData(0, 0, w, h);
    final px = image.data.toDart;
    for (var i = 0; i < px.length; i += 4) {
      final grey = .299 * px[i] + .587 * px[i + 1] + .114 * px[i + 2];
      final v = ((grey - 128) * 1.4 + 128).round();
      px[i] = px[i + 1] = px[i + 2] = v;
    }
    ctx.putImageData(web.ImageData(px.toJS, w, h.toJS), 0, 0);
    final grey = await _jpeg(canvas);

    final buffer = await colour.arrayBuffer().toDart;
    return (bytes: buffer.toDart.asUint8List(), colour: colour, grey: grey, size: Size(w.toDouble(), h.toDouble()));
  }

  static Future<web.Blob> _jpeg(web.HTMLCanvasElement canvas) {
    final done = Completer<web.Blob>();
    canvas.toBlob(
      ((web.Blob? b) => b == null ? done.completeError(StateError('Could not encode the photo')) : done.complete(b)).toJS,
      'image/jpeg',
      0.92.toJS,
    );
    return done.future;
  }

  static Future<void> _load(String src) {
    final done = Completer<void>();
    final script = web.HTMLScriptElement()
      ..src = src
      ..async = true;
    script.onload = ((web.Event _) => done.complete()).toJS;
    script.onerror = ((web.Event _) => done.completeError(StateError('Could not load $src'))).toJS;
    web.document.head!.append(script);
    return done.future;
  }
}

@JS('Tesseract')
external _Tesseract? get _tesseract;

/// Set by the page as `window.signswipeOcr = {langs, langPath}` to read
/// with its own language data instead of the CDN's.
@JS('signswipeOcr')
external _OcrConfig? get _config;

extension type _OcrConfig._(JSObject _) implements JSObject {
  external String get langs;
  external String get langPath;
}

extension type _Tesseract._(JSObject _) implements JSObject {
  external JSPromise<_Worker> createWorker(JSString langs, [JSNumber oem, JSObject options]);
}

extension type _Worker._(JSObject _) implements JSObject {
  external JSPromise<_Result> recognize(web.Blob image);
  external JSPromise<JSAny?> setParameters(JSObject parameters);
}

extension type _Result._(JSObject _) implements JSObject {
  external _Data get data;
}

extension type _Data._(JSObject _) implements JSObject {
  external JSArray<_Line>? get lines;
  external JSArray<_Block>? get blocks;
}

extension type _Block._(JSObject _) implements JSObject {
  external JSArray<_Paragraph> get paragraphs;
}

extension type _Paragraph._(JSObject _) implements JSObject {
  external JSArray<_Line> get lines;
}

extension type _Line._(JSObject _) implements JSObject {
  external JSArray<_Word> get words;
}

extension type _Word._(JSObject _) implements JSObject {
  external String get text;
  external double get confidence;
  external _BBox get bbox;
}

extension type _BBox._(JSObject _) implements JSObject {
  external double get x0;
  external double get y0;
  external double get x1;
  external double get y1;
}
