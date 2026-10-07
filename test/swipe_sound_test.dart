import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/models/settings.dart';
import 'package:sign_swipe/state/swipe_sound.dart';
import 'package:sign_swipe/ui/widgets/swipe_deck.dart';

void main() {
  test('swipe sound assets are short mono WAV files', () {
    for (final known in [true, false]) {
      final bytes = File('assets/${SwipeSound.assetFor(known: known)}').readAsBytesSync();
      expect(String.fromCharCodes(bytes.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(bytes.sublist(8, 12)), 'WAVE');
      final seconds = (bytes.length - 44) / (44100 * 2);
      expect(seconds, inInclusiveRange(0.1, 0.4));
    }
  });

  test('swipe sound setting defaults on and survives JSON', () {
    expect(const AppSettings().swipeSound, isTrue);
    final off = const AppSettings().copyWith(swipeSound: false);
    expect(AppSettings.fromJson(off.toJson()).swipeSound, isFalse);
  });

  testWidgets('onCommit fires as the card leaves, before onSwiped', (tester) async {
    final events = <String>[];
    final controller = SwipeDeckController();
    await tester.pumpWidget(MaterialApp(
      home: Center(
        child: SizedBox(
          width: 420,
          height: 520,
          child: SwipeDeck(
            controller: controller,
            itemCount: 2,
            cardBuilder: (context, i, showBack) => ColoredBox(color: Colors.blue, child: Text('card $i')),
            onCommit: (known) => events.add('commit $known'),
            onSwiped: (known, _) => events.add('swiped $known'),
          ),
        ),
      ),
    ));

    controller.swipe(known: false);
    await tester.pump();
    expect(events, ['commit false']);
    await tester.pumpAndSettle();
    expect(events, ['commit false', 'swiped false']);

    // A short drag snaps back: no sound.
    await tester.drag(find.byKey(SwipeDeck.topCardKey), const Offset(40, 0));
    await tester.pumpAndSettle();
    expect(events, hasLength(2));
  });
}
