import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/pump_app.dart';

/// The home header as designed: the camera logo, the name Signo with its o
/// in the accent, and search on the right; no underline, glow or profile
/// button (the profile is in the bottom tabs).
void main() {
  testWidgets('logo, Signo with an accented o, and search alone on the right', (tester) async {
    await pumpApp(tester);
    expect(find.byKey(const ValueKey('brand-logo')), findsOneWidget);
    expect(find.byKey(const ValueKey('header-glow')), findsNothing);
    expect(find.byKey(const ValueKey('header-profile')), findsNothing);
    expect(find.byTooltip('Search signs'), findsOneWidget);

    final name = find.text('Signo', findRichText: true);
    expect(name, findsOneWidget);
    TextSpan? o;
    tester.widget<RichText>(name).text.visitChildren((span) {
      if (span is TextSpan && span.text == 'o') o = span;
      return true;
    });
    expect(o, isNotNull);
    expect(o!.style?.color, Theme.of(tester.element(name)).colorScheme.primary);
    expect(find.text('SignSwipe'), findsNothing);
  });
}
