import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/ui/widgets/pinch_zoom_demo.dart';

import 'support/pump_app.dart';

/// The tutorial's last step shows how to pinch a photo: two fingers spread
/// as it grows and close in as it shrinks, again and again.
void main() {
  const title = 'Zoom with two fingers';

  // The step animates without end, so these tests pump frames by time
  // instead of waiting for everything to settle.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> next(WidgetTester tester) async {
    await tester.tap(find.text('Next'));
    await settle(tester);
  }

  double scale(WidgetTester tester) => tester.widget<Transform>(find.byKey(PinchZoomDemo.photoKey)).transform.getMaxScaleOnAxis();
  double spread(WidgetTester tester) =>
      (tester.getCenter(find.byKey(PinchZoomDemo.fingerKeys.$1)) - tester.getCenter(find.byKey(PinchZoomDemo.fingerKeys.$2))).distance;

  testWidgets('a fifth page after the three steps: title, the pinch demo, then the text; the last page', (tester) async {
    await pumpApp(tester, onboarded: false);
    await next(tester);
    expect(find.text('Read real Korean signs'), findsOneWidget);
    await next(tester);
    expect(find.text('Tap to check'), findsOneWidget);
    await next(tester);
    expect(find.text('Swipe left once you know it'), findsOneWidget, reason: 'the existing steps keep their order');
    expect(find.text('Next'), findsOneWidget, reason: 'no longer the last page');

    await next(tester);
    expect(find.text(title), findsOneWidget);
    expect(find.byType(PinchZoomDemo), findsOneWidget);
    expect(find.textContaining('Spread to zoom in'), findsOneWidget);
    expect(find.text('Start learning'), findsOneWidget);
    // Title on top, the demo in the middle, the text below it.
    final top = tester.getCenter(find.text(title)).dy;
    final mid = tester.getCenter(find.byType(PinchZoomDemo)).dy;
    final below = tester.getCenter(find.textContaining('Spread to zoom in')).dy;
    expect(top < mid && mid < below, isTrue);
    // Five dots, the last one lit.
    expect(find.byType(AnimatedContainer), findsNWidgets(5));

    // Back to the step before by swiping, and forward again with Next.
    await tester.fling(find.text(title), const Offset(400, 0), 1000);
    await settle(tester);
    expect(find.text('Swipe left once you know it'), findsOneWidget);
    await next(tester);
    expect(find.text(title), findsOneWidget);

    await tester.tap(find.text('Start learning'));
    await settle(tester);
    expect(find.text('Start swiping'), findsOneWidget);
  });

  testWidgets('the photo grows as the fingers spread and shrinks as they close in, over and over', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Center(child: PinchZoomDemo()))));
    final small = scale(tester);
    final closed = spread(tester);

    await tester.pump(PinchZoomDemo.cycle * 0.3);
    expect(scale(tester), greaterThan(small * 1.4), reason: 'zoomed in');
    expect(spread(tester), greaterThan(closed * 1.5), reason: 'the fingers apart');

    await tester.pump(PinchZoomDemo.cycle * 0.6);
    expect(scale(tester), closeTo(small, 0.01), reason: 'zoomed out again');
    expect(spread(tester), closeTo(closed, 1));

    await tester.pump(PinchZoomDemo.cycle * 0.4);
    expect(scale(tester), greaterThan(small * 1.4), reason: 'and again: it repeats');
  });

  testWidgets('while zoomed in the photo is dragged along', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Center(child: PinchZoomDemo()))));
    await tester.pump(PinchZoomDemo.cycle * 0.35);
    final before = tester.widget<Transform>(find.byKey(PinchZoomDemo.photoKey)).transform.getTranslation().x;
    await tester.pump(PinchZoomDemo.cycle * 0.12);
    final after = tester.widget<Transform>(find.byKey(PinchZoomDemo.photoKey)).transform.getTranslation().x;
    expect((after - before).abs(), greaterThan(5));
  });

  // The test font draws every letter as a wide box, so the existing steps'
  // text already runs past a phone this small here; what matters is that the
  // demo shrinks to fit inside the screen instead of being cut off.
  testWidgets('on a small phone screen the demo shrinks to fit inside it', (tester) async {
    await pumpApp(tester, onboarded: false, size: const Size(320, 568));
    for (var i = 0; i < 4; i++) {
      await next(tester);
    }
    expect(find.text(title), findsOneWidget);
    final demo = tester.getRect(find.byType(PinchZoomDemo));
    expect(demo.left >= 0 && demo.right <= 320 && demo.top >= 0 && demo.bottom <= 568, isTrue);
    expect(demo.width, lessThanOrEqualTo(320 - 64));
    tester.takeException(); // the test font's overflow, see above
  });

  testWidgets('the text names the study screen buttons, not ✓ / ✗ (QA M-1)', (tester) async {
    await pumpApp(tester, onboarded: false);
    for (var i = 0; i < 4; i++) {
      await next(tester);
    }
    final body = find.textContaining('Spread to zoom in');
    final text = tester.widget<Text>(body).data!;
    expect(text, contains('I know it'));
    expect(text, contains('Study later'));
    expect(text, isNot(contains('✓')));
  });
}
