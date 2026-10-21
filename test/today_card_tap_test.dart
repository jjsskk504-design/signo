import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/l10n/keep_words.dart';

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

  testWidgets('study done: "Today\'s study is" in white, "done!" in lime; the arrow says what it does', (tester) async {
    await pumpApp(tester, prefs: {'settings.v1': '{"onboarded":true,"haptics":false,"uiLanguage":"ko"}'});
    expect(find.byTooltip('스와이프 학습'), findsOneWidget, reason: 'the arrow is described for screen readers');
    await tester.tap(find.byIcon(Icons.arrow_forward_rounded));
    await tester.pumpAndSettle();
    while (find.text('외웠어요').evaluate().isNotEmpty) {
      await tester.tap(find.text('외웠어요'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('홈으로'));
    await tester.pumpAndSettle();

    // The sparkle after "완료!" is a placeholder in the text.
    final title = find.textContaining(keepWords('오늘 학습 완료!'), findRichText: true);
    expect(title, findsOneWidget);
    final spans = <TextSpan>[];
    tester.widget<RichText>(title).text.visitChildren((s) {
      if (s is TextSpan && s.text != null) spans.add(s);
      return true;
    });
    expect(spans.firstWhere((s) => s.text!.contains(keepWords('오늘 학습'))).style?.color ?? Colors.white, Colors.white);
    expect(spans.firstWhere((s) => s.text!.contains(keepWords('완료!'))).style?.color, const Color(0xFFB9F64A));
    expect(find.text(keepWords('내일 또 만나요. 몇 개 더 배워도 좋아요.')), findsOneWidget);
    expect(find.byTooltip('간판 더 배우기'), findsWidgets);
  });

  testWidgets('the ⋮ menu still opens its menu, not study', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byIcon(Icons.more_vert_rounded));
    await tester.pumpAndSettle();
    expect(find.text('See this sign'), findsOneWidget);
    expect(find.text('Know it'), findsNothing);
  });
}
