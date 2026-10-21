import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/pump_app.dart';

/// The status bar's icons suit the screen under them: light over the dark
/// study and camera screens, dark again on the light screens after leaving
/// them (QA M-5: they stayed white and could hardly be seen).
void main() {
  SystemUiOverlayStyle? styleAtTop(WidgetTester tester) => tester.binding.renderViews.first.debugLayer!.find<SystemUiOverlayStyle>(const Offset(20, 10));

  testWidgets('dark icons on home, light on the study screen, dark again after it', (tester) async {
    await pumpApp(tester);
    expect(styleAtTop(tester)?.statusBarIconBrightness, Brightness.dark);

    await tester.tap(find.text('Start swiping'));
    await tester.pumpAndSettle();
    expect(styleAtTop(tester)?.statusBarIconBrightness, Brightness.light);

    await tester.tap(find.byTooltip('End session'));
    await tester.pumpAndSettle();
    expect(styleAtTop(tester)?.statusBarIconBrightness, Brightness.dark);
  });
}
