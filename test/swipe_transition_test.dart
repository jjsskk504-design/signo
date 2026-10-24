import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/state/providers.dart';
import 'package:sign_swipe/ui/widgets/card_faces.dart';
import 'package:sign_swipe/ui/widgets/swipe_deck.dart';

import 'support/pump_app.dart';

/// The swipe moves only the card being read, sideways: no other card under
/// it, no tilt; a small note of what the swipe will do shows while it is
/// pulled and goes when let go; the answer is recorded once.
void main() {
  final top = find.byKey(SwipeDeck.topCardKey);

  testWidgets('one card, sideways, the note only while pulling, recorded once', (tester) async {
    await pumpApp(tester);
    await startStudy(tester);
    final container = ProviderScope.containerOf(tester.element(top));

    // Pulled left a little: only this card, with "I know it" on it.
    final pull = await tester.startGesture(tester.getCenter(top));
    await pull.moveBy(const Offset(-40, 0));
    await pull.moveBy(const Offset(-60, 30));
    await tester.pump();
    expect(find.byType(CardFront), findsOneWidget, reason: 'no next card under it');
    expect(find.byKey(const ValueKey('swipe-stamp-known')), findsOneWidget);
    final t = tester.widget<Transform>(find.descendant(of: top, matching: find.byType(Transform)).first).transform;
    expect(t.getTranslation().y, 0, reason: 'no drift up or down');
    expect(t.entry(0, 1), 0, reason: 'no tilt');

    // Let go short: it settles back and the note goes.
    await pull.up();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('swipe-stamp-known')), findsNothing);
    expect(find.text('0/2'), findsOneWidget);
    expect(container.read(progressProvider).today.reviews, 0);

    // A full swipe: the card goes out, then the next one, counted once.
    await tester.drag(top, const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text('1/2'), findsOneWidget);
    expect(container.read(progressProvider).today.reviews, 1);
    expect(find.byType(CardFront), findsOneWidget);

    // Pulling right shows "Go back" only on this card.
    final back = await tester.startGesture(tester.getCenter(top));
    await back.moveBy(const Offset(40, 0));
    await back.moveBy(const Offset(60, 0));
    await tester.pump();
    expect(find.byKey(const ValueKey('swipe-stamp-other')), findsOneWidget);
    expect(find.byType(CardFront), findsOneWidget);
    await back.up();
    await tester.pumpAndSettle();

    // Buttons and undo still work: the back button returns the card before.
    await tester.tap(find.byTooltip('Go back'));
    await tester.pumpAndSettle();
    expect(find.text('0/2'), findsOneWidget);
    expect(container.read(progressProvider).today.reviews, 0, reason: 'its answer taken back');
    await tester.tap(find.text('I know it'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.pumpAndSettle();
    expect(find.text('0/2'), findsOneWidget);
    expect(find.byType(CardFront), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
