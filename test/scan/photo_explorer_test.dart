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

/// Boxes drawn inside an area (none until it is chosen).
Finder drawnBox(int i) => find.descendant(of: find.byKey(ValueKey('area-$i')), matching: find.byType(Container));

void main() {
  test('zoom frames an area without going past 6x or below the whole photo', () {
    const stage = Size(400, 500), fitted = Size(375, 500);
    expect(PhotoExplorer.zoomFor(const NRect(.1, .8, .12, .03), fitted, stage), closeTo(6, 1e-9));
    expect(PhotoExplorer.zoomFor(const NRect(0, 0, 1, 1), fitted, stage), 1);
    expect(PhotoExplorer.zoomFor(const NRect(.3, .3, .4, .1), fitted, stage), closeTo(400 * .7 / (.4 * 375), 1e-9));
  });

  testWidgets('starts with the clean photo: no boxes until text is tapped', (tester) async {
    final s = await pumpExplorer(tester);
    expect(zoomOf(s), 1);
    expect(s.active, isNull);
    for (var i = 0; i < areas.length; i++) {
      expect(find.byKey(ValueKey('area-$i')), findsOneWidget);
      expect(drawnBox(i), findsNothing);
    }
    expect(find.textContaining('Tap any text in the photo'), findsOneWidget);
  });

  testWidgets('tapping text boxes it, zooms to it and reads only that text', (tester) async {
    final s = await pumpExplorer(tester);
    await tester.tap(find.byKey(const ValueKey('area-0')));
    await tester.pumpAndSettle();
    expect(s.active, 0);
    expect(zoomOf(s), greaterThan(1.5));
    expect(drawnBox(0), findsOneWidget);
    expect(drawnBox(1), findsNothing);
    expect(find.text('reading 나가는 곳'), findsOneWidget);

    // Another text is read fresh, not the previous one.
    await tester.tap(find.byTooltip('Back to the whole photo'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('area-2')));
    await tester.pumpAndSettle();
    expect(s.active, 2);
    expect(drawnBox(0), findsNothing);
    expect(find.text('reading COEX EXIT 5'), findsOneWidget);
    expect(find.text('reading 나가는 곳'), findsNothing);
  });

  testWidgets('a tap next to the letters still counts', (tester) async {
    final s = await pumpExplorer(tester);
    final box = tester.getRect(find.byKey(const ValueKey('area-2')));
    // Just above the text itself, inside the touch margin.
    await tester.tapAt(Offset(box.center.dx, box.top + 2));
    await tester.pumpAndSettle();
    expect(s.active, 2);
  });

  testWidgets('a tap away from any text says so', (tester) async {
    final s = await pumpExplorer(tester);
    final stage = tester.getRect(find.byType(InteractiveViewer));
    await tester.tapAt(stage.center + const Offset(-40, 0));
    await tester.pumpAndSettle();
    expect(s.active, isNull);
    expect(find.textContaining('no recognized text there'), findsOneWidget);
  });

  testWidgets('the chosen text ends up in the middle of the photo view', (tester) async {
    final s = await pumpExplorer(tester, initial: 1);
    final stage = tester.getRect(find.byType(InteractiveViewer));
    final box = tester.getRect(find.byKey(const ValueKey('area-1')));
    expect(box.center.dx, closeTo(stage.center.dx, 2));
    expect(box.center.dy, closeTo(stage.center.dy, 2));
    expect(s.active, 1);
  });

  testWidgets('back to the whole photo clears the choice', (tester) async {
    final s = await pumpExplorer(tester, initial: 0);
    await tester.tap(find.byTooltip('Back to the whole photo'));
    await tester.pumpAndSettle();
    expect(s.active, isNull);
    expect(zoomOf(s), 1);
    expect(drawnBox(0), findsNothing);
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
