// Writes every launcher size of the app icon (Android, iOS, web) from the
// artwork in docs/app_icon_source.webp:
//   flutter test test/tool/app_icon_test.dart --dart-define=ICONS=true
// The artwork is a rounded square on white. Launchers round the corners
// themselves, so only the square of green inside the rounded corners is
// used, edge to edge.
import 'dart:io';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

const enabled = bool.fromEnvironment('ICONS');
const source = 'docs/app_icon_source.webp';

/// The green square inside the artwork's rounded corners (in its 1254 px
/// image: the square spans 89–1163 and its corners reach 72 px in).
const crop = Rect.fromLTWH(169, 168, 914, 914);

/// The artwork's green square, filling the icon. [inset] shrinks it onto
/// [background] for maskable web icons, whose mask may cut a circle.
class AppIconPainter extends CustomPainter {
  AppIconPainter(this.image, {this.inset = 0, this.background = Colors.green});

  final ui.Image image;
  final double inset;
  final Color background;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..filterQuality = FilterQuality.high;
    final full = Offset.zero & size;
    if (inset == 0) {
      canvas.drawImageRect(image, crop, full, paint);
      return;
    }
    // Maskable: the same artwork blurred fills the room the mask may cut,
    // so the shrunk icon sits in its own colours with no hard edge.
    canvas.drawRect(full, Paint()..color = background);
    canvas.saveLayer(full, Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: size.width * .06, sigmaY: size.width * .06, tileMode: TileMode.clamp));
    canvas.drawImageRect(image, crop, full, paint);
    canvas.restore();
    final dst = Rect.fromCenter(center: size.center(Offset.zero), width: size.width * (1 - inset), height: size.height * (1 - inset));
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(dst, Radius.circular(dst.width * .18)));
    canvas.drawImageRect(image, crop, dst, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(AppIconPainter old) => old.image != image || old.inset != inset;
}

/// The average colour along the edge of [crop], to fill around a shrunk icon.
Future<Color> edgeColour(ui.Image image) async {
  final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  var r = 0, g = 0, b = 0, n = 0;
  void add(int x, int y) {
    final i = (y * image.width + x) * 4;
    r += data.getUint8(i);
    g += data.getUint8(i + 1);
    b += data.getUint8(i + 2);
    n++;
  }

  for (var t = crop.left.toInt(); t < crop.right; t += 4) {
    add(t, crop.top.toInt());
    add(t, crop.bottom.toInt() - 1);
  }
  for (var t = crop.top.toInt(); t < crop.bottom; t += 4) {
    add(crop.left.toInt(), t);
    add(crop.right.toInt() - 1, t);
  }
  return Color.fromARGB(255, r ~/ n, g ~/ n, b ~/ n);
}

Future<void> render(WidgetTester tester, ui.Image image, int px, String path, {double inset = 0, Color background = Colors.green}) async {
  final key = GlobalKey();
  await tester.binding.setSurfaceSize(Size(px.toDouble(), px.toDouble()));
  tester.view.devicePixelRatio = 1;
  await tester.pumpWidget(RepaintBoundary(
    key: key,
    child: SizedBox(
      width: px.toDouble(),
      height: px.toDouble(),
      child: CustomPaint(painter: AppIconPainter(image, inset: inset, background: background)),
    ),
  ));
  await tester.pump();
  await tester.runAsync(() async {
    final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final shot = await boundary.toImage();
    final bytes = await shot.toByteData(format: ui.ImageByteFormat.png);
    File(path)
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  testWidgets('app icons', (tester) async {
    late ui.Image image;
    late Color edge;
    await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(File(source).readAsBytesSync());
      image = (await codec.getNextFrame()).image;
      edge = await edgeColour(image);
    });

    const android = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192};
    for (final e in android.entries) {
      await render(tester, image, e.value, 'android/app/src/main/res/mipmap-${e.key}/ic_launcher.png');
      // Android 8+: an adaptive icon, 108 dp of which the launcher shows a
      // circle or rounded square about 72 dp across; the artwork keeps to
      // that middle, the blur filling the rest.
      await render(tester, image, e.value * 108 ~/ 48, 'android/app/src/main/res/mipmap-${e.key}/ic_launcher_background.png', inset: .4, background: edge);
    }

    const ios = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
    final contents = jsonDecode(File('$ios/Contents.json').readAsStringSync()) as Map<String, dynamic>;
    final done = <String>{};
    for (final img in (contents['images'] as List).cast<Map<String, dynamic>>()) {
      final name = img['filename'] as String;
      if (!done.add(name)) continue;
      final size = double.parse((img['size'] as String).split('x').first);
      final scale = int.parse((img['scale'] as String).replaceAll('x', ''));
      await render(tester, image, (size * scale).round(), '$ios/$name');
    }

    await render(tester, image, 192, 'web/icons/Icon-192.png');
    await render(tester, image, 512, 'web/icons/Icon-512.png');
    await render(tester, image, 192, 'web/icons/Icon-maskable-192.png', inset: .2, background: edge);
    await render(tester, image, 512, 'web/icons/Icon-maskable-512.png', inset: .2, background: edge);
    await render(tester, image, 32, 'web/favicon.png');
    await render(tester, image, 1024, 'docs/app_icon.png');
    await tester.binding.setSurfaceSize(null);
  }, skip: !enabled);
}
