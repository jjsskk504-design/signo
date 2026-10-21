import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/ui/widgets/card_faces.dart';
import 'package:sign_swipe/ui/widgets/card_zoom.dart';
import 'package:sign_swipe/ui/widgets/swipe_deck.dart';

import 'support/pump_app.dart';

/// The study card's photo zooms with two fingers, as the tutorial shows
/// (QA M-1): spread to zoom in, pinch to zoom out, drag a zoomed photo to
/// move it; to go on, zoom out (then swipe) or use the buttons.
void main() {
  Future<void> openSession(WidgetTester tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Start swiping'));
    await tester.pumpAndSettle();
  }

  Matrix4 zoomOf(WidgetTester tester) => tester.widget<Transform>(find.byKey(CardZoomed.transformKey).last).transform;
  double scale(WidgetTester tester) => zoomOf(tester).getMaxScaleOnAxis();
  String top(WidgetTester tester) => (tester.widget(find.byType(CardFront).last) as CardFront).card.id;

  Future<void> pinch(WidgetTester tester, {required double from, required double to}) async {
    final c = tester.getCenter(find.byKey(SwipeDeck.topCardKey));
    final a = await tester.startGesture(c - Offset(from, 0), pointer: 1);
    final b = await tester.startGesture(c + Offset(from, 0), pointer: 2);
    for (var i = 1; i <= 10; i++) {
      final d = from + (to - from) * i / 10;
      await a.moveTo(c - Offset(d, 0));
      await b.moveTo(c + Offset(d, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
  }

  testWidgets('spreading two fingers zooms the photo in, pinching zooms it out', (tester) async {
    await openSession(tester);
    expect(scale(tester), 1);
    await pinch(tester, from: 40, to: 120);
    expect(scale(tester), greaterThan(1.5));
    await pinch(tester, from: 120, to: 30);
    expect(scale(tester), 1);
  });

  testWidgets('a zoomed photo is dragged around instead of swiped away', (tester) async {
    await openSession(tester);
    final first = top(tester);
    await pinch(tester, from: 40, to: 120);
    final before = zoomOf(tester).getTranslation().x;
    await tester.drag(find.byKey(SwipeDeck.topCardKey), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(top(tester), first, reason: 'no swipe while zoomed in');
    expect(find.text('0/2'), findsOneWidget);
    expect(zoomOf(tester).getTranslation().x, lessThan(before), reason: 'the photo moved with the finger');

    // Zoomed out again, a swipe moves on as before.
    await pinch(tester, from: 120, to: 30);
    await tester.drag(find.byKey(SwipeDeck.topCardKey), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text('1/2'), findsOneWidget);
  });

  testWidgets('the buttons still answer while zoomed in, and the next card starts unzoomed', (tester) async {
    await openSession(tester);
    await pinch(tester, from: 40, to: 120);
    await tester.tap(find.text('Know it'));
    await tester.pumpAndSettle();
    expect(find.text('1/2'), findsOneWidget);
    expect(scale(tester), 1);
  });
}
