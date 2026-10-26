import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/models/deck.dart';
import 'package:sign_swipe/models/sign_card.dart';
import 'package:sign_swipe/state/providers.dart';
import 'package:sign_swipe/state/session_controller.dart';

import 'support/pump_app.dart';

/// Today's goal on the plan sheet: 5, 10, 15, 20, 30 and 직접 설정. A goal
/// larger than the chosen category's signs to study is locked and says how
/// many there are; changing the category moves the goal to one that fits;
/// the slider runs from 1 to the signs there are; the study goes through
/// exactly the goal's signs.
void main() {
  Deck deck(String id, int n) => Deck(id: id, title: {'en': 'Deck $id'}, category: id, level: 1, icon: '', cards: [
        for (var i = 0; i < n; i++) SignCard(id: '$id-$i', deckId: id, textKo: '가$id$i', romanization: 'ga', meaning: const {'en': 'x'}),
      ]);
  // 8, 17 and 30 new signs, and a category whose three signs are all
  // studied and not due yet: nothing to study there today.
  final decks = [deck('eight', 8), deck('seventeen', 17), deck('thirty', 30), deck('done', 3)];
  final later = DateTime.now().add(const Duration(days: 30)).toIso8601String();
  final studied = {
    for (var i = 0; i < 3; i++) 'done-$i': {'cardId': 'done-$i', 'box': 3, 'state': 'review', 'reviewCount': 1, 'dueAt': later},
  };

  /// The app with the saved goal [goal]; a daily limit of new signs high
  /// enough that every new sign here can be studied today.
  Future<void> openPlan(WidgetTester tester, {int goal = 15, int newLimit = 50}) async {
    await pumpApp(tester, decks: decks, size: const Size(420, 2200), prefs: {
      'settings.v1': jsonEncode({'onboarded': true, 'haptics': false, 'sessionSize': goal, 'dailyNewLimit': newLimit}),
      'progress.v1': jsonEncode(studied),
    });
    await tester.tap(find.text('Start swiping'));
    await tester.pumpAndSettle();
  }

  Future<void> category(WidgetTester tester, String id) async {
    final chip = find.byKey(ValueKey('plan-category-$id'));
    await tester.ensureVisible(chip);
    await tester.pumpAndSettle();
    await tester.tap(chip);
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, String key) async {
    final f = find.byKey(ValueKey(key));
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  bool enabled(WidgetTester tester, String goal) =>
      tester.widget<InkWell>(find.descendant(of: find.byKey(ValueKey('plan-goal-$goal')), matching: find.byType(InkWell))).onTap != null;
  Map<String, bool> buttons(WidgetTester tester) => {for (final g in ['5', '10', '15', '20', '30', 'custom']) g: enabled(tester, g)};
  String available(WidgetTester tester) =>
      tester.widget<RichText>(find.descendant(of: find.byKey(const ValueKey('plan-available')), matching: find.byType(RichText))).text.toPlainText();
  ButtonStyleButton start(WidgetTester tester) => tester.widget<ButtonStyleButton>(find.byKey(const ValueKey('plan-start')));

  testWidgets('8 signs: only 5 can be chosen, the rest are locked with "Up to 8"; the goal of 15 becomes all 8', (tester) async {
    await openPlan(tester);
    await category(tester, 'eight');
    expect(available(tester), 'Signs to study in this category: 8');
    expect(buttons(tester), {'5': true, '10': false, '15': false, '20': false, '30': false, 'custom': true});
    expect(find.text('Up to 8'), findsNWidgets(4));
    expect(find.text('This category has 8 signs to study, so the goal is 8.'), findsOneWidget);
    expect(find.text('Signs to study (8)'), findsOneWidget);
    expect(find.byKey(const ValueKey('plan-goal-slider')), findsOneWidget, reason: '8 is no button: the slider shows it');
    await press(tester, 'plan-goal-5');
    expect(find.text('Signs to study (5)'), findsOneWidget);
    expect(find.byKey(const ValueKey('plan-goal-slider')), findsNothing);
  });

  testWidgets('17 signs: 5, 10 and 15 can be chosen; 20 and 30 are locked', (tester) async {
    await openPlan(tester);
    await category(tester, 'seventeen');
    expect(buttons(tester), {'5': true, '10': true, '15': true, '20': false, '30': false, 'custom': true});
    expect(find.text('Up to 17'), findsNWidgets(2));
    expect(find.byKey(const ValueKey('plan-goal-adjusted')), findsNothing, reason: '15 fits');
    expect(find.text('Signs to study (15)'), findsOneWidget);
    // A locked goal does nothing.
    await tester.ensureVisible(find.byKey(const ValueKey('plan-goal-20')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('plan-goal-20')));
    await tester.pumpAndSettle();
    expect(find.text('Signs to study (15)'), findsOneWidget);
  });

  testWidgets('30 signs: every goal can be chosen; 30 studies all thirty', (tester) async {
    await openPlan(tester);
    await category(tester, 'thirty');
    expect(buttons(tester).values, everyElement(isTrue));
    await press(tester, 'plan-goal-30');
    expect(find.text('Signs to study (30)'), findsOneWidget);
    await press(tester, 'plan-start');
    final c = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
    final queue = c.read(sessionProvider)!.queue;
    expect(queue, hasLength(30));
    expect({for (final s in queue) s.deckId}, {'thirty'});
    expect(c.read(settingsProvider).sessionSize, 30, reason: 'the goal chosen is saved');
  });

  testWidgets("today's limit of new signs counts too: with 20 new a day, 30 of thirty is locked", (tester) async {
    await openPlan(tester, newLimit: 20);
    await category(tester, 'thirty');
    expect(available(tester), 'Signs to study in this category: 20');
    expect(buttons(tester), {'5': true, '10': true, '15': true, '20': true, '30': false, 'custom': true});
  });

  testWidgets('0 signs: every goal is locked, 학습 시작 is off and another category is suggested', (tester) async {
    await openPlan(tester);
    await category(tester, 'done');
    expect(available(tester), 'Signs to study in this category: 0');
    expect(buttons(tester).values, everyElement(isFalse));
    expect(find.text('No signs to study in this category right now. Choose another category.'), findsOneWidget);
    expect(start(tester).onPressed, isNull);
    // Another category brings it back.
    await category(tester, 'eight');
    expect(start(tester).onPressed, isNotNull);
  });

  testWidgets('직접 설정: a slider from 1 to the signs there are, the count following the drag', (tester) async {
    await openPlan(tester);
    await category(tester, 'seventeen');
    expect(find.byKey(const ValueKey('plan-goal-slider')), findsNothing);
    await press(tester, 'plan-goal-custom');
    Slider slider() => tester.widget<Slider>(find.byKey(const ValueKey('plan-goal-drag')));
    expect(slider().min, 1);
    expect(slider().max, 17);
    expect(find.text("Today's goal: 15"), findsOneWidget, reason: 'starts at the goal studied');
    expect(find.text('You can set 1 to 17.'), findsOneWidget);

    final drag = find.byKey(const ValueKey('plan-goal-drag'));
    await tester.ensureVisible(drag);
    await tester.pumpAndSettle();
    // All the way left: 1.
    await tester.drag(drag, const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(slider().value, 1);
    expect(find.text("Today's goal: 1"), findsOneWidget);
    expect(find.text('Signs to study (1)'), findsOneWidget);
    // All the way right: 17, no more.
    await tester.drag(drag, const Offset(600, 0));
    await tester.pumpAndSettle();
    expect(slider().value, 17);
    expect(find.text("Today's goal: 17"), findsOneWidget);
    expect(find.text('Signs to study (17)'), findsOneWidget);
    // While dragging the number moves with it.
    final gesture = await tester.startGesture(tester.getCenter(drag));
    await gesture.moveBy(const Offset(-120, 0));
    await tester.pump();
    final during = slider().value.round();
    expect(during, lessThan(17));
    expect(find.text("Today's goal: $during"), findsOneWidget);
    await gesture.up();
    await tester.pumpAndSettle();
    final c = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
    expect(c.read(settingsProvider).sessionSize, slider().value.round(), reason: 'saved when the drag ends');

    // A category with fewer signs: the slider ends there, the goal within it.
    await press(tester, 'plan-goal-custom');
    await tester.drag(drag, const Offset(600, 0));
    await tester.pumpAndSettle();
    await category(tester, 'eight');
    expect(slider().max, 8);
    expect(slider().value, 8);
    expect(find.text('Signs to study (8)'), findsOneWidget);
  });

  testWidgets('changing the category moves the goal to one that fits, and back', (tester) async {
    await openPlan(tester);
    await category(tester, 'thirty');
    await press(tester, 'plan-goal-30');
    expect(find.text('Signs to study (30)'), findsOneWidget);
    await category(tester, 'seventeen');
    expect(find.text('Signs to study (17)'), findsOneWidget);
    expect(find.text('This category has 17 signs to study, so the goal is 17.'), findsOneWidget);
    await category(tester, 'eight');
    expect(find.text('Signs to study (8)'), findsOneWidget);
    await category(tester, 'thirty');
    expect(find.text('Signs to study (30)'), findsOneWidget, reason: 'the goal asked for, where it fits');
    expect(find.byKey(const ValueKey('plan-goal-adjusted')), findsNothing);
  });

  testWidgets('the study goes through the goal and counts as before', (tester) async {
    await openPlan(tester);
    await category(tester, 'eight');
    await press(tester, 'plan-goal-5');
    await press(tester, 'plan-start');
    final c = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
    final queue = [...c.read(sessionProvider)!.queue];
    expect(queue, hasLength(5));
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.text('I know it'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Session complete'), findsOneWidget);
    final progress = c.read(progressProvider);
    expect(progress.log.everStudied, containsAll([for (final s in queue) s.id]));
    expect(progress.today.newCards, 5);
    expect([for (final s in queue) progress.of(s.id).isNew], everyElement(isFalse));
  });

  for (final (width, id, max) in [(420.0, 'seventeen', 17), (320.0, 'eight', 8), (360.0, 'thirty', 30), (800.0, 'seventeen', 17)]) {
    testWidgets('the marks stand where their values are on the track: max $max, ${width.toInt()} wide', (tester) async {
      await pumpApp(tester, decks: decks, size: Size(width, 2200), prefs: {
        'settings.v1': jsonEncode({'onboarded': true, 'haptics': false, 'sessionSize': 15, 'dailyNewLimit': 50}),
        'progress.v1': jsonEncode(studied),
      });
      await tester.tap(find.text('Start swiping'));
      await tester.pumpAndSettle();
      await category(tester, id);
      await press(tester, 'plan-goal-custom');
      final drag = find.byKey(const ValueKey('plan-goal-drag'));
      await tester.ensureVisible(drag);
      await tester.pumpAndSettle();
      final box = tester.getRect(find.byKey(const ValueKey('plan-goal-slider')));
      final track = tester.getRect(drag);
      final marks = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('plan-goal-mark-'));
      final values = [
        for (final e in marks.evaluate()) int.parse(((e.widget.key! as ValueKey<String>).value).split('-').last),
      ]..sort();
      expect(values.first, 1);
      expect(values.last, max);
      for (final m in values) {
        final number = tester.getRect(find.descendant(of: find.byKey(ValueKey('plan-goal-mark-$m')), matching: find.text('$m')));
        // Inside the card.
        expect(number.left, greaterThanOrEqualTo(box.left));
        expect(number.right, lessThanOrEqualTo(box.right));
        // Its place on the track: (m - 1) / (max - 1) of the way along it.
        final expected = track.left + 16 + (track.width - 32) * (m - 1) / (max - 1);
        expect(number.center.dx, closeTo(expected, .5), reason: 'mark $m');
        // And the thumb agrees: a tap on the track right above it picks m.
        await tester.tapAt(Offset(number.center.dx, track.center.dy));
        await tester.pumpAndSettle();
        expect(tester.widget<Slider>(drag).value, m, reason: 'a tap above $m');
        expect(find.text("Today's goal: $m"), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
