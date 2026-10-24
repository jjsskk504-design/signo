import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/ui/widgets/sign_editor_sheet.dart';

/// On a phone with gesture navigation the app draws under the navigation
/// bar; the last button of a sheet must stay above it, where a tap is not
/// taken for the home gesture.
void main() {
  testWidgets("Save to My Signs keeps its Save button above the navigation bar", (tester) async {
    // The emulator's Pixel: 1080×2400 at 2.625, a 63px navigation bar.
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    tester.view.padding = const FakeViewPadding(bottom: 63);
    tester.view.viewPadding = const FakeViewPadding(bottom: 63);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(child: TextButton(onPressed: () => showSignEditor(context, korean: '커피숍'), child: const Text('open'))),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final save = find.widgetWithText(FilledButton, 'Save');
    expect(save, findsOneWidget);
    const height = 2400 / 2.625, bar = 63 / 2.625;
    expect(tester.getRect(save).bottom, lessThanOrEqualTo(height - bar));
  });
}
