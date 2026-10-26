import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/state/providers.dart';
import 'package:sign_swipe/ui/widgets/card_faces.dart';
import 'package:sign_swipe/ui/widgets/swipe_deck.dart';

import 'support/pump_app.dart';

/// The swipe tilts the card being read and flies it out, while the card
/// under it comes up; what the swipe will do shows on the card only while it
/// is pulled. Once a card has gone it is not drawn back in place for even a
/// frame (no afterimage), a pull let go short leaves nothing behind, and
/// each answer is recorded once.
void main() {
  final top = find.byKey(SwipeDeck.topCardKey);
  String idOf(Element e) => (e.widget as CardFront).card.id;

  /// The card on top, and how far it is moved and turned.
  ({String id, double dx, double turn}) topCard(WidgetTester tester) {
    final transforms = find.descendant(of: top, matching: find.byType(Transform));
    final moved = tester.widget<Transform>(transforms.at(0)).transform;
    final turned = tester.widget<Transform>(transforms.at(1)).transform;
    return (
      id: idOf(find.descendant(of: top, matching: find.byType(CardFront)).evaluate().single),
      dx: moved.getTranslation().x,
      turn: turned.entry(0, 1),
    );
  }

  Finder stampOnTop(String text) => find.descendant(of: top, matching: find.text(text));

  /// The cards that can be seen: those not faded all the way out (the deck
  /// keeps the next card built, invisible, under the top one).
  Set<String> seen() => {
        for (final e in find.byType(CardFront).evaluate())
          if (() {
            var o = 1.0;
            e.visitAncestorElements((a) {
              if (a.widget is Opacity) o *= (a.widget as Opacity).opacity;
              return true;
            });
            return o > .01;
          }())
            idOf(e),
      };

  testWidgets('a pull tilts the card over the next one and, let go short, leaves nothing behind', (tester) async {
    await pumpApp(tester);
    await startStudy(tester);
    final container = ProviderScope.containerOf(tester.element(top));
    final first = topCard(tester).id;

    final pull = await tester.startGesture(tester.getCenter(top));
    await pull.moveBy(const Offset(-40, 0));
    await pull.moveBy(const Offset(-60, 0));
    await tester.pump();
    final pulled = topCard(tester);
    expect(pulled.id, first);
    expect(pulled.dx, lessThan(0));
    expect(pulled.turn, isNot(0), reason: 'tilted as it goes');
    expect(seen().length, 2, reason: 'the next card under it');
    expect(stampOnTop('I know it'), findsOneWidget, reason: 'the note on the card, once');

    await pull.up();
    await tester.pumpAndSettle();
    final settled = topCard(tester);
    expect(settled.id, first);
    expect(settled.dx, 0);
    expect(settled.turn, 0);
    expect(stampOnTop('I know it'), findsNothing);
    expect(seen(), {first}, reason: 'the card under it hidden again');
    expect(find.text('1 / 2'), findsOneWidget);
    expect(container.read(progressProvider).today.reviews, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a card swiped away never comes back for a frame, and is counted once', (tester) async {
    await pumpApp(tester);
    await startStudy(tester);
    final container = ProviderScope.containerOf(tester.element(top));
    final first = topCard(tester).id;

    // Let go past the threshold, then watch every frame until it settles.
    final pull = await tester.startGesture(tester.getCenter(top));
    for (var i = 0; i < 6; i++) {
      await pull.moveBy(const Offset(-40, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await pull.up();
    var lastDx = topCard(tester).dx;
    var gone = false;
    for (var frame = 0; frame < 60; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
      final now = topCard(tester);
      if (now.id == first) {
        expect(gone, isFalse, reason: 'the swiped card drawn again at frame $frame');
        expect(now.dx, lessThanOrEqualTo(lastDx), reason: 'it only moves out, at frame $frame');
        lastDx = now.dx;
      } else {
        gone = true;
        expect(now.dx, 0, reason: 'the next card in place at once, frame $frame');
      }
    }
    expect(gone, isTrue);
    await tester.pumpAndSettle();
    expect(find.text('2 / 2'), findsOneWidget);
    expect(container.read(progressProvider).today.reviews, 1);
    expect(seen().length, 1);
    expect(stampOnTop('I know it'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a second tap while the card is flying is not a second answer', (tester) async {
    await pumpApp(tester);
    await startStudy(tester);
    final container = ProviderScope.containerOf(tester.element(top));

    await tester.tap(find.text('I know it'));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(find.text('I know it'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('2 / 2'), findsOneWidget);
    expect(container.read(progressProvider).today.reviews, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('going back uncovers the card before, which ends up alone in place', (tester) async {
    await pumpApp(tester);
    await startStudy(tester);
    final container = ProviderScope.containerOf(tester.element(top));
    final first = topCard(tester).id;
    await tester.tap(find.text('I know it'));
    await tester.pumpAndSettle();
    final second = topCard(tester).id;
    expect(second, isNot(first));

    // Pulled right, the card before shows under this one, with "Go back".
    final back = await tester.startGesture(tester.getCenter(top));
    await back.moveBy(const Offset(40, 0));
    await back.moveBy(const Offset(60, 0));
    await tester.pump();
    expect(seen(), {first, second});
    expect(stampOnTop('Go back'), findsOneWidget);

    // Past the threshold: every frame shows the card going out or the card
    // before in place, never both on top nor the card going out again.
    for (var i = 0; i < 4; i++) {
      await back.moveBy(const Offset(40, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await back.up();
    var returned = false;
    for (var frame = 0; frame < 60; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
      if (top.evaluate().isEmpty) continue; // the card before alone, about to be the top card
      final now = topCard(tester);
      if (now.id == first) {
        returned = true;
      } else {
        expect(returned, isFalse, reason: 'the card that went out drawn again at frame $frame');
      }
    }
    await tester.pumpAndSettle();
    final settled = topCard(tester);
    expect(settled.id, first);
    expect(settled.dx, 0);
    expect(settled.turn, 0);
    expect(seen(), {first}, reason: 'nothing left over under it');
    expect(stampOnTop('Go back'), findsNothing);
    expect(find.text('1 / 2'), findsOneWidget);
    expect(container.read(progressProvider).today.reviews, 0, reason: 'its answer taken back');

    // The buttons and undo still work.
    await tester.tap(find.text('I know it'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.pumpAndSettle();
    expect(find.text('1 / 2'), findsOneWidget);
    expect(seen().length, 1);
    expect(tester.takeException(), isNull);
  });
}
