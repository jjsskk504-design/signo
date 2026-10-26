import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/pump_app.dart';

/// The difficulty cards: the same figures as before (signs, marked "I know
/// it", share), a bar exactly as long as the share, and 집중 학습 starting
/// that difficulty's study, on a phone and on a wide screen.
void main() {
  for (final size in const [Size(360, 1600), Size(900, 1600)]) {
    testWidgets('one of two easy signs known: 50% and a half-filled bar, at ${size.width.toInt()} wide', (tester) async {
      final known = {
        'k1': {'cardId': 'k1', 'box': 3, 'state': 'review', 'reviewCount': 1, 'lastKnown': true},
      };
      await pumpApp(tester, size: size, prefs: {'progress.v1': jsonEncode(known)});
      await openStudy(tester);
      final easy = find.byKey(const ValueKey('difficulty-easy'));
      await tester.ensureVisible(easy);
      await tester.pumpAndSettle();
      expect(find.descendant(of: easy, matching: find.text('2')), findsOneWidget);
      expect(find.descendant(of: easy, matching: find.text('1')), findsOneWidget);
      expect(find.descendant(of: easy, matching: find.text('50%')), findsNWidgets(2), reason: 'the figure and the label by the bar');

      final bar = tester.getRect(find.descendant(of: easy, matching: find.byKey(const ValueKey('difficulty-bar'))));
      final fill = tester.getRect(find.descendant(of: easy, matching: find.byKey(const ValueKey('difficulty-bar-fill'))));
      expect(fill.width, closeTo(bar.width * .5, 1));
      expect(fill.left, bar.left);

      // The button sits at the card's top right, and starts the study.
      final card = tester.getRect(easy);
      final button = tester.getRect(find.byKey(const ValueKey('focus-easy')));
      expect(button.right, greaterThan(card.right - 40));
      expect(button.top, lessThan(card.top + 40));
      await tester.tap(find.byKey(const ValueKey('focus-easy')));
      await tester.pumpAndSettle();
      expect(sessionSigns(tester), isNotEmpty);
      expect(tester.takeException(), isNull);
    });
  }
}
