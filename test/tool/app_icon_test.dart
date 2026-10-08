// Draws the app icon and writes every launcher size (Android, iOS, web):
//   flutter test test/tool/app_icon_test.dart --dart-define=ICONS=true
// The glyphs use Noto Sans KR (SIL Open Font License), read from Windows.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const enabled = bool.fromEnvironment('ICONS');
const brand = Color(0xFF0A9A00);

/// A white signboard, slightly tilted, reading 간판 in brand green.
/// [inset] shrinks the artwork for maskable web icons (safe zone).
class AppIcon extends StatelessWidget {
  const AppIcon({super.key, this.inset = 0});

  final double inset;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final s = c.maxWidth;
      final plateW = s * .74 * (1 - inset), plateH = s * .46 * (1 - inset);
      return ColoredBox(
        color: brand,
        child: Center(
          child: Transform.rotate(
            angle: -0.10,
            child: Container(
              width: plateW,
              height: plateH,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(plateH * .2),
                boxShadow: [BoxShadow(color: const Color(0x55003300), blurRadius: s * .04, offset: Offset(0, s * .025))],
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: plateW * .1),
                child: FittedBox(
                  child: Text(
                    '간판',
                    style: TextStyle(
                      fontFamily: 'Noto Sans KR',
                      fontVariations: const [FontVariation('wght', 900)],
                      fontWeight: FontWeight.w900,
                      color: brand,
                      height: 1.15,
                      fontSize: s * .3,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    });
  }
}

Future<void> render(WidgetTester tester, int px, String path, {double inset = 0}) async {
  final key = GlobalKey();
  await tester.binding.setSurfaceSize(Size(px.toDouble(), px.toDouble()));
  tester.view.devicePixelRatio = 1;
  await tester.pumpWidget(Directionality(
    textDirection: TextDirection.ltr,
    child: RepaintBoundary(key: key, child: SizedBox(width: px.toDouble(), height: px.toDouble(), child: AppIcon(inset: inset))),
  ));
  await tester.pump();
  await tester.runAsync(() async {
    final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File(path)
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  testWidgets('app icons', (tester) async {
    final font = FontLoader('Noto Sans KR')
      ..addFont(Future.value(ByteData.sublistView(File('C:/Windows/Fonts/NotoSansKR-VF.ttf').readAsBytesSync())));
    await font.load();

    const android = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192};
    for (final e in android.entries) {
      await render(tester, e.value, 'android/app/src/main/res/mipmap-${e.key}/ic_launcher.png');
    }

    const ios = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
    final contents = jsonDecode(File('$ios/Contents.json').readAsStringSync()) as Map<String, dynamic>;
    final done = <String>{};
    for (final img in (contents['images'] as List).cast<Map<String, dynamic>>()) {
      final name = img['filename'] as String;
      if (!done.add(name)) continue;
      final size = double.parse((img['size'] as String).split('x').first);
      final scale = int.parse((img['scale'] as String).replaceAll('x', ''));
      await render(tester, (size * scale).round(), '$ios/$name');
    }

    await render(tester, 192, 'web/icons/Icon-192.png');
    await render(tester, 512, 'web/icons/Icon-512.png');
    await render(tester, 192, 'web/icons/Icon-maskable-192.png', inset: .2);
    await render(tester, 512, 'web/icons/Icon-maskable-512.png', inset: .2);
    await render(tester, 32, 'web/favicon.png');
    await render(tester, 1024, 'docs/app_icon.png');
    await tester.binding.setSurfaceSize(null);
  }, skip: !enabled);
}
