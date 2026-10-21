import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/pump_app.dart';

/// The study tab's "Categories collected" label shows whole on a phone,
/// in English and in the longer Vietnamese (QA L-3: "Categories collect…").
void main() {
  for (final (lang, label) in [('en', 'Categories collected'), ('vi', 'Danh mục đã sưu tầm')]) {
    testWidgets('$lang: "$label" is not cut short', (tester) async {
      await pumpApp(tester, size: const Size(390, 1400), prefs: {'settings.v1': '{"onboarded":true,"haptics":false,"uiLanguage":"$lang"}'});
      await tester.tap(find.byKey(const ValueKey('tab-study')));
      await tester.pumpAndSettle();
      final text = tester.renderObject<RenderParagraph>(find.text(label));
      expect(text.didExceedMaxLines, isFalse);
    });
  }
}
