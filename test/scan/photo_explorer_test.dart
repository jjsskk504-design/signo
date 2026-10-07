import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/scan/photo_explorer.dart';
import 'package:sign_swipe/scan/quality/frame_analyzer.dart';

const areas = [
  PhotoArea('나가는 곳', NRect(.60, .10, .20, .06)),
  PhotoArea('삼성동 방면', NRect(.62, .20, .15, .04)),
  PhotoArea('COEX EXIT 5', NRect(.10, .80, .12, .03)),
];

Future<PhotoExplorerState> pumpExplorer(WidgetTester tester, {int? initial}) async {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: PhotoExplorer(
        image: const ColoredBox(color: Colors.blueGrey),
        imageSize: const Size(1200, 1600),
        areas: areas,
        initial: initial,
        areaBuilder: (context, i) => Text('reading ${areas[i].label}'),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return tester.state<PhotoExplorerState>(find.byType(PhotoExplorer));
}

double zoomOf(PhotoExplorerState s) => s.transform.value.getMaxScaleOnAxis();

void main() {
  test('zoom frames an area without going past 6x or below the whole photo', () {
    const stage = Size(400, 500), fitted = Size(375, 500);
    expect(PhotoExplorer.zoomFor(const NRect(.1, .8, .12, .03), fitted, stage), closeTo(6, 1e-9));
    expect(PhotoExplorer.zoomFor(const NRect(0, 0, 1, 1), fitted, stage), 1);
    expect(PhotoExplorer.zoomFor(const NRect(.3, .3, .4, .1), fitted, stage), closeTo(400 * .7 / (.4 * 375), 1e-9));
  });

  testWidgets('starts with the whole photo and every area numbered', (tester) async {
    final s = await pumpExplorer(tester);
    expect(zoomOf(s), 1);
    expect(s.active, isNull);
    for (var i = 0; i < areas.length; i++) {
      expect(find.byKey(ValueKey('area-$i')), findsOneWidget);
    }
    expect(find.textContaining('Tap a numbered area'), findsOneWidget);
  });

  testWidgets('tapping an area zooms to it and reads only that area', (tester) async {
    final s = await pumpExplorer(tester);
    await tester.tap(find.byKey(const ValueKey('area-0')));
    await tester.pumpAndSettle();
    expect(s.active, 0);
    expect(zoomOf(s), greaterThan(1.5));
    expect(find.text('reading 나가는 곳'), findsOneWidget);
    expect(find.text('1 / 3'), findsOneWidget);

    // Another area is read fresh, not the previous one.
    final chip = find.widgetWithText(ChoiceChip, 'COEX EXIT 5');
    await tester.ensureVisible(chip);
    await tester.pumpAndSettle();
    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(s.active, 2);
    expect(find.text('reading COEX EXIT 5'), findsOneWidget);
    expect(find.text('reading 나가는 곳'), findsNothing);
  });

  testWidgets('the chosen area ends up in the middle of the photo view', (tester) async {
    final s = await pumpExplorer(tester, initial: 1);
    final stage = tester.getRect(find.byType(InteractiveViewer));
    final box = tester.getRect(find.byKey(const ValueKey('area-1')));
    expect(box.center.dx, closeTo(stage.center.dx, 2));
    expect(box.center.dy, closeTo(stage.center.dy, 2));
    expect(s.active, 1);
  });

  testWidgets('next, previous and whole photo', (tester) async {
    final s = await pumpExplorer(tester, initial: 0);
    await tester.tap(find.byTooltip('Next area'));
    await tester.pumpAndSettle();
    expect(s.active, 1);
    await tester.tap(find.byTooltip('Previous area'));
    await tester.pumpAndSettle();
    expect(s.active, 0);
    await tester.tap(find.byTooltip('Back to the whole photo'));
    await tester.pumpAndSettle();
    expect(s.active, isNull);
    expect(zoomOf(s), 1);
  });

  testWidgets('zoom buttons zoom in and out within limits', (tester) async {
    final s = await pumpExplorer(tester);
    await tester.tap(find.byTooltip('Zoom in'));
    await tester.pumpAndSettle();
    expect(zoomOf(s), closeTo(1.6, 1e-6));
    await tester.tap(find.byTooltip('Zoom out'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Zoom out'));
    await tester.pumpAndSettle();
    expect(zoomOf(s), 1);
  });
}
