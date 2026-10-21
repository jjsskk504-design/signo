// Writes every launcher size of the app icon (Android, iOS, web) from the
// artwork in docs/app_icon_source.webp:
//   flutter test test/tool/app_icon_test.dart --dart-define=ICONS=true
// The artwork is a rounded square filling its 1254 px image, black in the
// corners. Wherever the icon may be transparent it keeps that rounded
// square shape, so it reads as a square on every launcher; iOS (no
// transparency) and maskable web icons, which the system rounds itself,
// get the square inside the corners, edge to edge.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

const enabled = bool.fromEnvironment('ICONS');
const source = 'docs/app_icon_source.webp';

/// The artwork's corner radius, as a share of its side (the black corners
/// reach 87 px in along the diagonal of the 1254 px image).
const cornerShare = .24;

/// The square inside the black corners, for icons the system rounds.
const inside = Rect.fromLTWH(92, 92, 1070, 1070);

/// How [AppIconPainter] lays the artwork out.
enum IconStyle {
  /// The rounded square filling the icon, transparent in the corners.
  rounded,

  /// The square inside the corners, edge to edge, no transparency.
  fullBleed,

  /// Android 8+ adaptive icon (108 dp, of which the launcher shows a shape
  /// about 72 dp across, a circle on many phones): the square inside the
  /// corners, small enough that the camera shows whole in that circle,
  /// with the same artwork blurred filling the rest.
  adaptive,
}

class AppIconPainter extends CustomPainter {
  AppIconPainter(this.image, this.style);

  final ui.Image image;
  final IconStyle style;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..filterQuality = FilterQuality.high;
    final whole = Offset.zero & Size(image.width.toDouble(), image.height.toDouble());
    switch (style) {
      case IconStyle.fullBleed:
        canvas.drawImageRect(image, inside, Offset.zero & size, paint);
      case IconStyle.adaptive:
        final full = Offset.zero & size;
        canvas.saveLayer(full, Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: size.width * .05, sigmaY: size.width * .05, tileMode: TileMode.clamp));
        canvas.drawImageRect(image, inside, full, paint);
        canvas.restore();
        // The circle is 36 of 108 dp across from the centre: at .68 the
        // square's edge (.34) stays just outside it and the camera inside.
        canvas.drawImageRect(image, inside, Rect.fromCenter(center: size.center(Offset.zero), width: size.width * .68, height: size.height * .68), paint);
      case IconStyle.rounded:
        final side = size.width;
        final dst = Rect.fromCenter(center: size.center(Offset.zero), width: side, height: side);
        canvas.save();
        canvas.clipRRect(RRect.fromRectAndRadius(dst.deflate(side * .004), Radius.circular(side * cornerShare)));
        canvas.drawImageRect(image, whole, dst, paint);
        canvas.restore();
    }
  }

  @override
  bool shouldRepaint(AppIconPainter old) => old.image != image || old.style != style;
}

Future<void> render(WidgetTester tester, ui.Image image, int px, String path, IconStyle style) async {
  final key = GlobalKey();
  await tester.binding.setSurfaceSize(Size(px.toDouble(), px.toDouble()));
  tester.view.devicePixelRatio = 1;
  await tester.pumpWidget(RepaintBoundary(
    key: key,
    child: SizedBox(width: px.toDouble(), height: px.toDouble(), child: CustomPaint(painter: AppIconPainter(image, style))),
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
    await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(File(source).readAsBytesSync());
      image = (await codec.getNextFrame()).image;
    });

    const android = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192};
    for (final e in android.entries) {
      await render(tester, image, e.value, 'android/app/src/main/res/mipmap-${e.key}/ic_launcher.png', IconStyle.rounded);
      await render(tester, image, e.value * 108 ~/ 48, 'android/app/src/main/res/mipmap-${e.key}/ic_launcher_background.png', IconStyle.adaptive);
    }

    const ios = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
    final contents = jsonDecode(File('$ios/Contents.json').readAsStringSync()) as Map<String, dynamic>;
    final done = <String>{};
    for (final img in (contents['images'] as List).cast<Map<String, dynamic>>()) {
      final name = img['filename'] as String;
      if (!done.add(name)) continue;
      final size = double.parse((img['size'] as String).split('x').first);
      final scale = int.parse((img['scale'] as String).replaceAll('x', ''));
      await render(tester, image, (size * scale).round(), '$ios/$name', IconStyle.fullBleed);
    }

    await render(tester, image, 192, 'web/icons/Icon-192.png', IconStyle.rounded);
    await render(tester, image, 512, 'web/icons/Icon-512.png', IconStyle.rounded);
    await render(tester, image, 192, 'web/icons/Icon-maskable-192.png', IconStyle.fullBleed);
    await render(tester, image, 512, 'web/icons/Icon-maskable-512.png', IconStyle.fullBleed);
    await render(tester, image, 32, 'web/favicon.png', IconStyle.rounded);
    await render(tester, image, 1024, 'docs/app_icon.png', IconStyle.rounded);
    await tester.binding.setSurfaceSize(null);
  }, skip: !enabled);
}
