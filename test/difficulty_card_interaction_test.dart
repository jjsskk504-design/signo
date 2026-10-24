import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/models/deck.dart';
import 'package:sign_swipe/models/sign_card.dart';

import 'support/pump_app.dart';

/// The difficulty cards as buttons: the whole card opens that difficulty's
/// focused study (once, also through 집중 학습), lifts and glows under the
/// mouse, and opens from the keyboard; still with reduced motion.
void main() {
  final deck = Deck(id: 'food', title: const {'en': 'Food'}, category: 'food', level: 1, icon: '', cards: [
    for (final (id, level) in [('e1', 1), ('e2', 1), ('m1', 2), ('h1', 3)])
      SignCard(id: id, deckId: 'food', textKo: '가$id', romanization: 'ga', meaning: const {'en': 'x'}, level: level),
  ]);

  Future<Finder> card(WidgetTester tester, String name) async {
    final f = find.byKey(ValueKey('difficulty-$name'));
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    return f;
  }

  for (final (name, title, sign) in [('easy', 'Focus on Easy', 'e1'), ('medium', 'Focus on Medium', 'm1'), ('hard', 'Focus on Hard', 'h1')]) {
    testWidgets('a tap on the $name card, off its button, opens its focused study', (tester) async {
      await pumpApp(tester, decks: [deck]);
      final f = await card(tester, name);
      // The bottom left, on the bar: no button there.
      await tester.tapAt(tester.getRect(f).bottomLeft + const Offset(30, -12));
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('plan-signs')), matching: find.textContaining('가$sign')), findsOneWidget);
    });
  }

  testWidgets('집중 학습 opens it once, not again through the card', (tester) async {
    await pumpApp(tester, decks: [deck]);
    await card(tester, 'easy');
    await tester.tap(find.byKey(const ValueKey('focus-easy')));
    await tester.pumpAndSettle();
    expect(find.text('Focus on Easy'), findsOneWidget, reason: 'one sheet');
  });

  testWidgets('under the mouse it lifts and its edge brightens; it settles back after', (tester) async {
    await pumpApp(tester, decks: [deck]);
    final f = await card(tester, 'medium');
    final before = tester.getRect(f);
    BoxDecoration deco() => (tester.widget<AnimatedContainer>(f).decoration! as BoxDecoration);
    final edge = deco().border!.top.color.a;

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(f));
    await tester.pumpAndSettle();
    final lifted = tester.getRect(f);
    expect(before.top - lifted.top, inInclusiveRange(3, 5));
    expect(deco().border!.top.color.a, greaterThan(edge));
    expect(RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1), SystemMouseCursors.click);

    await mouse.moveTo(const Offset(1, 1));
    await tester.pumpAndSettle();
    expect(tester.getRect(f).top, before.top);
    expect(deco().border!.top.color.a, edge);
  });

  testWidgets('Tab to a card, then Enter opens it', (tester) async {
    await pumpApp(tester, decks: [deck]);
    await card(tester, 'hard');
    final node = Focus.of(tester.element(find.descendant(of: find.byKey(const ValueKey('difficulty-hard')), matching: find.byType(Column)).first));
    node.requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Focus on Hard'), findsOneWidget);
  });

  testWidgets('with reduced motion it does not move', (tester) async {
    await pumpApp(tester, decks: [deck]);
    final f = await card(tester, 'easy');
    final before = tester.getRect(f);
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpAndSettle();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(f));
    await tester.pump();
    expect(tester.getRect(f).top, before.top);
  });
}
