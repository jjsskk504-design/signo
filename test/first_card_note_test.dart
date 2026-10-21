import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/pump_app.dart';

/// "This is the first card." shows above the answer buttons, never over
/// them (QA L-12).
void main() {
  testWidgets('the note sits above Go back and Know it', (tester) async {
    await pumpApp(tester, size: const Size(390, 844));
    await tester.tap(find.text('Start swiping'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Go back'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // The bar itself, not the SnackBar's whole box with its margins.
    final note = tester.getRect(find.ancestor(of: find.text('This is the first card.'), matching: find.byType(Material)).first);
    final buttons = tester.getRect(find.text('Know it')).top;
    expect(note.bottom, lessThanOrEqualTo(buttons), reason: 'the note covers the buttons');
    // Still tappable while the note shows.
    await tester.tap(find.text('Know it'));
    await tester.pumpAndSettle();
    expect(find.text('1/2'), findsOneWidget);
  });
}
