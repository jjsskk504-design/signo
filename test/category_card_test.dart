import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/ui/screens/deck_page.dart';
import 'package:sign_swipe/ui/widgets/sign_collection.dart' show categoryEdge, categoryLook;

import 'support/pump_app.dart';

/// The category cards on the study tab: the real counts, the whole card and
/// its arrow open the category (once), and the card lifts under the mouse.
void main() {
  Future<Finder> food(WidgetTester tester, {Map<String, Object> prefs = const {}}) async {
    await pumpApp(tester, prefs: prefs);
    await tester.tap(find.byKey(const ValueKey('tab-study')));
    await tester.pumpAndSettle();
    final f = find.byKey(const ValueKey('category-card-food'));
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    return f;
  }

  testWidgets('one of two signs studied: the counts, 50% and its words', (tester) async {
    final studied = {'k1': {'cardId': 'k1', 'box': 3, 'state': 'review', 'reviewCount': 1, 'lastKnown': true}};
    final f = await food(tester, prefs: {'progress.v1': jsonEncode(studied)});
    expect(find.descendant(of: f, matching: find.text('1 sign / goal 2')), findsOneWidget);
    expect(find.descendant(of: f, matching: find.text('50%')), findsOneWidget);
    expect(find.descendant(of: f, matching: find.text('김밥')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a tap anywhere on the card opens the category; the arrow opens it once', (tester) async {
    final f = await food(tester);
    await tester.tapAt(tester.getRect(f).centerLeft + const Offset(40, 0));
    await tester.pumpAndSettle();
    expect(find.byType(DeckPage), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.descendant(of: f, matching: find.byIcon(Icons.chevron_right_rounded)));
    await tester.pumpAndSettle();
    expect(find.byType(DeckPage), findsOneWidget, reason: 'one page, not two');
  });

  testWidgets('under the mouse it lifts a few pixels, and settles back', (tester) async {
    final f = await food(tester);
    // The card's own content moves; its slot in the list does not.
    final icon = find.descendant(of: f, matching: find.byIcon(Icons.restaurant)).first;
    final before = tester.getRect(icon);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(f));
    await tester.pumpAndSettle();
    expect(before.top - tester.getRect(icon).top, closeTo(3, .5));
    await mouse.moveTo(const Offset(1, 1));
    await tester.pumpAndSettle();
    expect(tester.getRect(icon).top, before.top);
  });

  test('every category has its own colour, the five asked for as given', () {
    expect(categoryEdge.keys.toSet(), containsAll(categoryLook.keys), reason: 'none left without one');
    expect(categoryEdge.values.toSet(), hasLength(categoryEdge.length), reason: 'no two alike');
    expect(categoryEdge['spots'], const Color(0xFF65F542));
    expect(categoryEdge['food'], const Color(0xFFFFC83D));
    expect(categoryEdge['menu'], const Color(0xFF36A8FF));
    expect(categoryEdge['transit'], const Color(0xFFFF5B62));
    expect(categoryEdge['notices'], const Color(0xFFC65CFF));
  });
}
