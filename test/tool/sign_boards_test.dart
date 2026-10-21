// Finds each card photo's signboard (the whole board, not just its letters)
// for the home card's scan corners, and draws contact sheets to check them:
//   flutter test test/tool/sign_boards_test.dart --dart-define=BOARDS=<out dir>
// Writes <out>/boards.json ({photo key: [left, top, width, height]} in
// shares of the photo, or null where no board stands out) and
// <out>/sheet_N.png (blue: the card's letters, lime: the board found).
//
// The board is the run of its own background colour around the card's
// letters: the commonest colour inside the letters' box, flood-filled
// outwards, kept within a few letter-boxes of them so a wall of the same
// colour doesn't count.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

const out = String.fromEnvironment('BOARDS');

/// Photos whose board was found wrongly, checked by eye on the contact
/// sheets (the colour runs on into the shop front or the food).
const rejected = {'gimbap7', 'food-naengmyeon', 'svc-hwanjeon', 'svc-setakso', 'menu-banchan', 'taneun0'};

/// The analysis size: photos are scaled to this width.
const work = 220;

class _Pixels {
  _Pixels(this.w, this.h, this.data);
  final int w, h;
  final ByteData data;
  List<int> at(int x, int y) {
    final i = (y * w + x) * 4;
    return [data.getUint8(i), data.getUint8(i + 1), data.getUint8(i + 2)];
  }
}

double _dist(List<int> a, List<int> b) =>
    math.sqrt(math.pow(a[0] - b[0], 2) + math.pow(a[1] - b[1], 2) + math.pow(a[2] - b[2], 2).toDouble());

/// The board round [text] (shares of the photo) in [px], or null.
List<double>? _findBoard(_Pixels px, Rect text) {
  final t = Rect.fromLTRB(text.left * px.w, text.top * px.h, text.right * px.w, text.bottom * px.h);
  // The commonest colour in the letters' box, in coarse buckets.
  final counts = <int, int>{};
  final sums = <int, List<int>>{};
  for (var y = t.top.floor(); y < t.bottom.ceil(); y++) {
    for (var x = t.left.floor(); x < t.right.ceil(); x++) {
      if (x < 0 || y < 0 || x >= px.w || y >= px.h) continue;
      final c = px.at(x, y);
      final k = (c[0] ~/ 24) << 16 | (c[1] ~/ 24) << 8 | (c[2] ~/ 24);
      counts[k] = (counts[k] ?? 0) + 1;
      final s = sums.putIfAbsent(k, () => [0, 0, 0]);
      for (var i = 0; i < 3; i++) {
        s[i] += c[i];
      }
    }
  }
  if (counts.isEmpty) return null;
  final top = counts.entries.reduce((a, b) => a.value >= b.value ? a : b);
  final bg = [for (final v in sums[top.key]!) v ~/ top.value];

  // Flood-fill that colour from inside the box, kept within a few boxes.
  final limit = Rect.fromCenter(center: t.center, width: t.width * 4.2 + 8, height: t.height * 5.0 + 8)
      .intersect(Rect.fromLTWH(0, 0, px.w.toDouble(), px.h.toDouble()));
  final seen = Uint8List(px.w * px.h);
  final queue = <int>[];
  for (var y = t.top.floor(); y < t.bottom.ceil(); y++) {
    for (var x = t.left.floor(); x < t.right.ceil(); x++) {
      if (x < 0 || y < 0 || x >= px.w || y >= px.h) continue;
      if (_dist(px.at(x, y), bg) < 42) {
        seen[y * px.w + x] = 1;
        queue.add(y * px.w + x);
      }
    }
  }
  var l = t.left, r = t.right, tp = t.top, b = t.bottom;
  var n = 0;
  while (queue.isNotEmpty) {
    final i = queue.removeLast();
    final x = i % px.w, y = i ~/ px.w;
    n++;
    l = math.min(l, x.toDouble());
    r = math.max(r, x + 1.0);
    tp = math.min(tp, y.toDouble());
    b = math.max(b, y + 1.0);
    for (final (dx, dy) in const [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
      final nx = x + dx, ny = y + dy;
      if (nx < limit.left || ny < limit.top || nx >= limit.right || ny >= limit.bottom) continue;
      final j = ny * px.w + nx;
      if (seen[j] == 1) continue;
      if (_dist(px.at(nx, ny), bg) < 42) {
        seen[j] = 1;
        queue.add(j);
      }
    }
  }
  final board = Rect.fromLTRB(l, tp, r, b);
  // Leaked into the wall (it filled the whole search area) or found
  // nothing beyond the letters: no board to frame.
  final leaked = board.width >= limit.width - 2 && board.height >= limit.height - 2;
  if (leaked || n < t.width * t.height * .3) return null;
  // Spread far past the letters (into a shop front of the same colour) or
  // to three edges of the photo: not a board.
  final edges = [board.left <= 1, board.top <= 1, board.right >= px.w - 1, board.bottom >= px.h - 1].where((e) => e).length;
  if (board.height > t.height * 3 || board.width > t.width * 3.5 || edges >= 3) return null;
  // Half the photo or more is a shop front or a wall, not a board.
  if (board.width * board.height > px.w * px.h * .5) return null;
  return [board.left / px.w, board.top / px.h, board.width / px.w, board.height / px.h].map((v) => double.parse(v.toStringAsFixed(4))).toList();
}

void main() {
  testWidgets('sign boards', (tester) async {
    final decks = (jsonDecode(File('assets/content/decks.json').readAsStringSync()) as Map)['decks'] as List;
    final photos = (jsonDecode(File('assets/content/photos.json').readAsStringSync()) as Map)['photos'] as Map;
    String plain(String s) => s.replaceAll(RegExp(r'\s'), '');
    final result = <String, List<double>?>{};
    final shots = <(String, ui.Image, Rect, List<double>?)>[];
    for (final d in decks) {
      for (final c in (d['cards'] as List).cast<Map>()) {
        final key = c['photo'] as String?;
        if (key == null || result.containsKey(key)) continue;
        final p = photos[key] as Map?;
        if (p == null || p['asset'] == null) continue;
        final sign = plain(c['textKo'] as String);
        final areas = [for (final a in (p['areas'] as List? ?? const []).cast<Map>()) a];
        final own = [
          for (final a in areas)
            if (a['text'] case final String text)
              if (plain(text).contains(sign) || (plain(text).length > 1 && sign.contains(plain(text)))) a
        ];
        final boxes = [
          for (final a in own.isEmpty ? areas : own) (a['box'] as List).map((v) => (v as num).toDouble()).toList()
        ];
        if (boxes.isEmpty) continue;
        final text = boxes
            .map((b) => Rect.fromLTWH(b[0], b[1], b[2], b[3]))
            .reduce((a, b) => a.expandToInclude(b));
        late ui.Image img;
        late _Pixels px;
        await tester.runAsync(() async {
          final codec = await ui.instantiateImageCodec(File(p['asset'] as String).readAsBytesSync(), targetWidth: work);
          img = (await codec.getNextFrame()).image;
          px = _Pixels(img.width, img.height, (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!);
        });
        final board = rejected.contains(key) ? null : _findBoard(px, text);
        result[key] = board;
        shots.add((key, img, text, board));
      }
    }
    Directory(out).createSync(recursive: true);
    File('$out/boards.json').writeAsStringSync(const JsonEncoder.withIndent(' ').convert(result));

    // Contact sheets, 5 × 6 per page.
    const cols = 5, rows = 6, cell = 240.0;
    for (var page = 0; page * cols * rows < shots.length; page++) {
      final part = shots.skip(page * cols * rows).take(cols * rows).toList();
      final key = GlobalKey();
      await tester.binding.setSurfaceSize(const Size(cols * cell, rows * cell));
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(
          key: key,
          child: ColoredBox(
            color: Colors.black,
            child: Wrap(children: [
              for (final (name, img, text, board) in part)
                SizedBox(
                  width: cell,
                  height: cell,
                  child: Stack(children: [
                    Positioned.fill(child: CustomPaint(painter: _Sheet(img, text, board))),
                    Positioned(left: 2, top: 2, child: Text(name, style: const TextStyle(fontSize: 10, color: Colors.yellow))),
                  ]),
                ),
            ]),
          ),
        ),
      ));
      await tester.pump();
      await tester.runAsync(() async {
        final shot = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
        final bytes = await shot.toByteData(format: ui.ImageByteFormat.png);
        File('$out/sheet_${page + 1}.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }
    await tester.binding.setSurfaceSize(null);
  }, skip: out.isEmpty);
}

class _Sheet extends CustomPainter {
  _Sheet(this.img, this.text, this.board);
  final ui.Image img;
  final Rect text;
  final List<double>? board;

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width / img.width, size.height / img.height);
    final dst = Rect.fromLTWH(0, 0, img.width * s, img.height * s);
    canvas.drawImageRect(img, Offset.zero & Size(img.width.toDouble(), img.height.toDouble()), dst, Paint());
    Rect at(double l, double t, double w, double h) => Rect.fromLTWH(dst.left + l * dst.width, dst.top + t * dst.height, w * dst.width, h * dst.height);
    canvas.drawRect(at(text.left, text.top, text.width, text.height), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Colors.blue);
    final b = board;
    if (b != null) {
      canvas.drawRect(at(b[0], b[1], b[2], b[3]), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = const Color(0xFFB9F64A));
    }
  }

  @override
  bool shouldRepaint(_Sheet old) => false;
}
