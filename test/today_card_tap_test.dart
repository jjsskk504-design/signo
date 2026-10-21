import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/pump_app.dart';

/// Today's sign opens study with a tap anywhere on its picture; there is
/// no separate arrow button. The ⋮ menu still opens its own menu.
void main() {
  testWidgets('a tap on the picture starts study', (tester) async {
    await pumpApp(tester);
    expect(find.byIcon(Icons.arrow_forward_rounded), findsNothing);
    await tester.tap(find.byKey(const ValueKey('today-frame')));
    await tester.pumpAndSettle();
    expect(find.text('Did you remember this sign?', findRichText: true).evaluate().isNotEmpty || find.text('Know it').evaluate().isNotEmpty, isTrue);
  });

  testWidgets('the ⋮ menu still opens its menu, not study', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byIcon(Icons.more_vert_rounded));
    await tester.pumpAndSettle();
    expect(find.text('See this sign'), findsOneWidget);
    expect(find.text('Know it'), findsNothing);
  });
}
