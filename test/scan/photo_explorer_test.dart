import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/scan/photo_explorer.dart';
import 'package:sign_swipe/scan/quality/frame_analyzer.dart';
import 'package:sign_swipe/scan/region.dart';

const areas = [
  PhotoArea('나가는 곳', NRect(.60, .10, .20, .06)),
  PhotoArea('삼성동 방면', NRect(.62, .20, .15, .04)),
  PhotoArea('COEX EXIT 5', NRect(.10, .80, .12, .03)),
];

/// The boxes the explorer asked to read, in order.
late List<NRect> asked;

/// A reader that finds the areas mostly inside the box dragged out, as the
/// app's readers do: the first of them, or none.
Future<int?> insideReader(NRect box) async {
  asked.add(box);
  final inside = boxesInside([for (final a in areas) a.box], box);
  return inside.isEmpty ? null : inside.first;
}

Future<PhotoExplorerState> pumpExplorer(WidgetTester tester, {int? initial, bool callout = false, RegionReader? reader, double details = 0}) async {
  asked = [];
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
        onRegion: reader ?? insideReader,
        areaBuilder: (context, i) => Column(children: [Text('reading ${areas[i].label}'), SizedBox(height: details)]),
        calloutBuilder: callout ? (context, i) => Text('means ${areas[i].label}') : null,
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return tester.state<PhotoExplorerState>(find.byType(PhotoExplorer));
}

double zoomOf(PhotoExplorerState s) => s.transform.value.getMaxScaleOnAxis();

/// The area's place on screen (its screen reader node follows the zoom).
Rect onScreen(WidgetTester tester, int i) => tester.getRect(find.byKey(ValueKey('area-$i')));

/// Drags from [from] to [to] with [kind], in steps, as a hand would.
Future<void> drag(WidgetTester tester, Offset from, Offset to, {PointerDeviceKind kind = PointerDeviceKind.touch, bool settle = true}) async {
  final g = await tester.startGesture(from, kind: kind, buttons: kPrimaryButton);
  for (var t = 1; t <= 5; t++) {
    await g.moveTo(Offset.lerp(from, to, t / 5)!);
    await tester.pump();
  }
  await g.up();
  if (settle) await tester.pumpAndSettle();
}

/// Drags a little outside [r], all round.
Future<void> dragAround(WidgetTester tester, Rect r, {PointerDeviceKind kind = PointerDeviceKind.touch}) =>
    drag(tester, r.topLeft - const Offset(4, 4), r.bottomRight + const Offset(4, 4), kind: kind);

Finder get selection => find.byKey(const ValueKey('selection'));
String hint(WidgetTester tester) => tester.widget<Text>(find.byKey(const ValueKey('photo-hint'))).data!;

void main() {
  test('zoom frames an area without going past 6x or below the whole photo', () {
    const stage = Size(400, 500), fitted = Size(375, 500);
    expect(PhotoExplorer.zoomFor(const NRect(.1, .8, .12, .03), fitted, stage), closeTo(6, 1e-9));
    expect(PhotoExplorer.zoomFor(const NRect(0, 0, 1, 1), fitted, stage), 1);
    expect(PhotoExplorer.zoomFor(const NRect(.3, .3, .4, .1), fitted, stage), closeTo(400 * .7 / (.4 * 375), 1e-9));
  });

  testWidgets('starts with the clean photo and the hint: nothing chosen, nothing read', (tester) async {
    final s = await pumpExplorer(tester);
    expect(zoomOf(s), 1);
    expect(s.active, isNull);
    expect(selection, findsNothing);
    expect(hint(tester), 'Drag over the text you want to analyze.');
    expect(asked, isEmpty);
  });

  testWidgets('a tap on text chooses nothing', (tester) async {
    final s = await pumpExplorer(tester);
    await tester.tapAt(onScreen(tester, 0).center);
    await tester.pumpAndSettle();
    expect(s.active, isNull);
    expect(selection, findsNothing);
    expect(asked, isEmpty, reason: 'nothing read by a tap');
  });

  for (final kind in [PointerDeviceKind.mouse, PointerDeviceKind.touch]) {
    testWidgets('${kind.name}: the box follows the drag, and on release only it is read', (tester) async {
      final s = await pumpExplorer(tester);
      final r = onScreen(tester, 0);
      final g = await tester.startGesture(r.topLeft - const Offset(4, 4), kind: kind, buttons: kPrimaryButton);
      await g.moveTo(r.center);
      await tester.pump();
      // While dragging: a box from the start to the finger, nothing read yet.
      final live = tester.getRect(find.byKey(const ValueKey('selection-drag')));
      expect(live.left, closeTo(r.left - 4, 4));
      expect(live.right, closeTo(r.center.dx, 4));
      expect(asked, isEmpty);
      await g.moveTo(r.bottomRight + const Offset(4, 4));
      await tester.pump();
      await g.up();
      await tester.pumpAndSettle();

      expect(asked, hasLength(1));
      expect(shareInside(areas[0].box, asked.single), closeTo(1, 1e-9), reason: 'the text dragged over is inside');
      expect(shareInside(areas[1].box, asked.single), 0, reason: 'the line below is not');
      expect(s.active, 0);
      expect(selection, findsOneWidget);
      expect(find.text('reading 나가는 곳'), findsOneWidget);
      expect(find.text('reading 삼성동 방면'), findsNothing);
    });
  }

  testWidgets('the drag can start anywhere, even off the text, and is kept inside the photo', (tester) async {
    await pumpExplorer(tester);
    final stage = tester.getRect(find.byType(InteractiveViewer));
    // From the top left corner of the view, past the photo's edge.
    await drag(tester, stage.topLeft + const Offset(1, 1), stage.center);
    expect(asked, hasLength(1));
    final b = asked.single;
    expect(b.left, closeTo(0, .01));
    expect(b.top, closeTo(0, .01));
    expect(b.width, greaterThan(.3));
    expect(hint(tester), 'No text found in that area. Drag over the text again.');
    expect(selection, findsNothing);
  });

  testWidgets('a new drag replaces the area before', (tester) async {
    final s = await pumpExplorer(tester);
    await dragAround(tester, onScreen(tester, 0));
    expect(s.active, 0);
    await tester.tap(find.byTooltip('Back to the whole photo'));
    await tester.pumpAndSettle();
    await dragAround(tester, onScreen(tester, 2));
    expect(s.active, 2);
    expect(selection, findsOneWidget, reason: 'one box at a time');
    expect(shareInside(areas[2].box, s.selection!), closeTo(1, 1e-9));
    expect(shareInside(areas[0].box, s.selection!), 0);
    expect(find.text('reading COEX EXIT 5'), findsOneWidget);
    expect(find.text('reading 나가는 곳'), findsNothing);
    // Without going back first: a drag right away replaces it too (here
    // over plain photo, so the old reading goes and nothing new is found).
    final stage = tester.getRect(find.byType(InteractiveViewer));
    await drag(tester, stage.topLeft + const Offset(20, 20), stage.topLeft + const Offset(140, 90));
    expect(asked, hasLength(3));
    expect(s.active, isNull);
    expect(selection, findsNothing);
    expect(find.text('reading COEX EXIT 5'), findsNothing);
  });

  testWidgets('zoomed in, the box is the same part of the photo as on screen', (tester) async {
    final s = await pumpExplorer(tester);
    // A double tap on the line zooms in there.
    final at = onScreen(tester, 1).center;
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(at);
    await tester.pumpAndSettle();
    expect(zoomOf(s), closeTo(2.5, 1e-6));
    expect(asked, isEmpty, reason: 'zooming reads nothing');
    final r = onScreen(tester, 1);
    final stage = tester.getRect(find.byType(InteractiveViewer));
    expect(stage.contains(r.center), isTrue, reason: 'the line is on screen at this zoom');
    await drag(tester, r.topLeft, r.bottomRight);
    final b = asked.single;
    final a = areas[1].box;
    // Within a pixel of the photo at 1200 × 1600.
    expect(b.left, closeTo(a.left, 1 / 1200 * 4));
    expect(b.top, closeTo(a.top, 1 / 1600 * 4));
    expect(b.width, closeTo(a.width, 1 / 1200 * 8));
    expect(b.height, closeTo(a.height, 1 / 1600 * 8));
    expect(s.active, 1);
  });

  testWidgets('too small an area is not read and says so', (tester) async {
    final s = await pumpExplorer(tester);
    final c = onScreen(tester, 0).center;
    // Past a finger's slop (a drag, not a tap), but under 24 × 16.
    await drag(tester, c, c + const Offset(22, 12));
    expect(asked, isEmpty);
    expect(s.active, isNull);
    expect(hint(tester), 'That area is too small. Drag over the text again.');
  });

  testWidgets('no text in the area, or reading failing, says so and keeps nothing', (tester) async {
    await pumpExplorer(tester, reader: (box) async => null);
    await dragAround(tester, onScreen(tester, 0));
    expect(hint(tester), 'No text found in that area. Drag over the text again.');
    expect(selection, findsNothing);

    await pumpExplorer(tester, reader: (box) async => throw StateError('no reader'));
    await dragAround(tester, onScreen(tester, 0));
    expect(hint(tester), "Couldn't read that area. Try again.");
    expect(selection, findsNothing);
  });

  testWidgets('while reading, it says so; a drag taken away keeps the area before', (tester) async {
    final done = Completer<int?>();
    final s = await pumpExplorer(tester, reader: (box) {
      asked.add(box);
      return asked.length == 1 ? done.future : insideReader(box);
    });
    await drag(tester, onScreen(tester, 0).topLeft - const Offset(4, 4), onScreen(tester, 0).bottomRight + const Offset(4, 4), settle: false);
    await tester.pump();
    expect(find.byKey(const ValueKey('photo-reading')), findsOneWidget);
    expect(selection, findsOneWidget, reason: 'the box shows while it is read');
    done.complete(0);
    await tester.pumpAndSettle();
    expect(s.active, 0);

    // A drag the system cancels (a call, a gesture of its own).
    final g = await tester.startGesture(onScreen(tester, 0).center + const Offset(0, 80));
    await g.moveBy(const Offset(60, 40));
    await tester.pump();
    await g.cancel();
    await tester.pumpAndSettle();
    expect(s.active, 0);
    expect(selection, findsOneWidget);
    expect(asked, hasLength(1), reason: 'nothing more read');
  });

  testWidgets('two fingers move the photo instead of drawing a box', (tester) async {
    final s = await pumpExplorer(tester);
    await tester.tap(find.byTooltip('Zoom in'));
    await tester.pumpAndSettle();
    final before = s.transform.value.getTranslation();
    final c = tester.getCenter(find.byType(InteractiveViewer));
    final a = await tester.startGesture(c - const Offset(30, 0));
    final b = await tester.startGesture(c + const Offset(30, 0));
    for (var i = 0; i < 5; i++) {
      await a.moveBy(const Offset(10, 6));
      await b.moveBy(const Offset(10, 6));
      await tester.pump();
    }
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
    expect(asked, isEmpty);
    expect(selection, findsNothing);
    expect(s.transform.value.getTranslation(), isNot(before), reason: 'the photo moved');
  });

  testWidgets('the callout sits next to the area dragged out, inside the photo view', (tester) async {
    final s = await pumpExplorer(tester, callout: true);
    await dragAround(tester, onScreen(tester, 2));
    expect(s.active, 2);
    final stage = tester.getRect(find.byType(InteractiveViewer));
    final box = tester.getRect(selection);
    final card = tester.getRect(find.byKey(const ValueKey('callout-2')));
    expect(find.text('means COEX EXIT 5'), findsOneWidget);
    expect(stage.contains(card.topLeft) && stage.contains(card.bottomRight), isTrue);
    expect(card.overlaps(box), isFalse);
  });

  testWidgets('the area read stays in view, and clear of its callout, when the panel below grows', (tester) async {
    final s = await pumpExplorer(tester, callout: true, details: 300);
    await dragAround(tester, onScreen(tester, 1));
    expect(s.active, 1);
    final stage = tester.getRect(find.byType(InteractiveViewer));
    final box = tester.getRect(selection);
    expect(stage.contains(box.topLeft) && stage.contains(box.bottomRight), isTrue, reason: 'box $box in view $stage');
    expect(tester.getRect(find.byKey(const ValueKey('callout-1'))).overlaps(box), isFalse);
  });

  testWidgets('back to the whole photo clears the area', (tester) async {
    final s = await pumpExplorer(tester);
    await dragAround(tester, onScreen(tester, 0));
    await tester.tap(find.byTooltip('Back to the whole photo'));
    await tester.pumpAndSettle();
    expect(s.active, isNull);
    expect(zoomOf(s), 1);
    expect(selection, findsNothing);
    expect(hint(tester), 'Drag over the text you want to analyze.');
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

  testWidgets('screen readers, which cannot drag, can still choose a text', (tester) async {
    final handle = tester.ensureSemantics();
    final s = await pumpExplorer(tester);
    tester.semantics.tap(find.semantics.byLabel('삼성동 방면'));
    await tester.pumpAndSettle();
    expect(s.active, 1);
    handle.dispose();
  });

  testWidgets('a long reading is said to be slow, and can be cancelled; a drag meanwhile asks nothing more', (tester) async {
    final never = Completer<int?>();
    final s = await pumpExplorer(tester, reader: (box) {
      asked.add(box);
      return never.future;
    });
    await drag(tester, onScreen(tester, 0).topLeft - const Offset(4, 4), onScreen(tester, 0).bottomRight + const Offset(4, 4), settle: false);
    await tester.pump();
    expect(find.byKey(const ValueKey('photo-reading')), findsOneWidget);
    expect(find.byKey(const ValueKey('photo-reading-slow')), findsNothing, reason: 'not slow yet');
    // Another drag while it is read: no second request.
    await drag(tester, onScreen(tester, 1).topLeft - const Offset(4, 4), onScreen(tester, 1).bottomRight + const Offset(4, 4), settle: false);
    await tester.pump();
    expect(asked, hasLength(1));
    await tester.pump(PhotoExplorerState.slowAfter + const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('photo-reading-slow')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('photo-reading-cancel')));
    await tester.pump();
    expect(find.byKey(const ValueKey('photo-reading')), findsNothing, reason: 'no endless wait');
    expect(selection, findsNothing);
    expect(s.active, isNull);
    // A late answer for the cancelled reading changes nothing.
    never.complete(0);
    await tester.pumpAndSettle();
    expect(s.active, isNull);
  });

  testWidgets('after a failure, the same area can be tried again', (tester) async {
    var fail = true;
    final s = await pumpExplorer(tester, reader: (box) async {
      asked.add(box);
      if (fail) throw const RegionMessage('The analysis took too long. Try again.', RegionTrouble.failed);
      return 0;
    });
    await dragAround(tester, onScreen(tester, 0));
    expect(hint(tester), 'The analysis took too long. Try again.');
    expect(find.byKey(const ValueKey('photo-retry')), findsOneWidget);
    fail = false;
    await tester.tap(find.byKey(const ValueKey('photo-retry')));
    await tester.pumpAndSettle();
    expect(asked, hasLength(2));
    expect(asked[1], asked[0], reason: 'the same area');
    expect(s.active, 0);
  });

  testWidgets('a photo problem offers no retry (it would read the same)', (tester) async {
    await pumpExplorer(tester, reader: (box) async => throw const RegionMessage('blurry', RegionTrouble.quality));
    await dragAround(tester, onScreen(tester, 0));
    expect(find.byKey(const ValueKey('photo-retry')), findsNothing);
  });
}
