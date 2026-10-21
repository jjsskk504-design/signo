import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/pump_app.dart';

/// Today's sign opens study with a tap anywhere on its picture, and with
/// its arrow button as before. The ⋮ menu still opens its own menu.
void main() {
  testWidgets('a tap on the picture starts study', (tester) async {
    await pumpApp(tester);
    expect(find.byIcon(Icons.arrow_forward_rounded), findsOneWidget, reason: 'the arrow stays');
    await tester.tap(find.byKey(const ValueKey('today-frame')));
    await tester.pumpAndSettle();
    expect(find.text('Did you remember this sign?', findRichText: true).evaluate().isNotEmpty || find.text('Know it').evaluate().isNotEmpty, isTrue);
  });

  testWidgets('the arrow starts study too', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byIcon(Icons.arrow_forward_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Know it'), findsOneWidget);
  });

  testWidgets('the ⋮ menu still opens its menu, not study', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byIcon(Icons.more_vert_rounded));
    await tester.pumpAndSettle();
    expect(find.text('See this sign'), findsOneWidget);
    expect(find.text('Know it'), findsNothing);
  });
}
