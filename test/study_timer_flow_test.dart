import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/state/providers.dart';

import 'support/pump_app.dart';

/// Today's study as the learner goes through it: the plan with a goal
/// time, the clock and the counts while studying, "학습할 간판", the notice
/// at the goal time (going on, then ending), and the session's result.
void main() {
  testWidgets('a goal time: the clock runs, the goal is announced, and ending keeps every answer', (tester) async {
    var now = DateTime(2026, 10, 24, 9);
    await pumpApp(tester, overrides: [clockProvider.overrideWithValue(() => now)]);

    // The plan: a 5-minute goal.
    await tester.tap(find.text('Start swiping'));
    await tester.pumpAndSettle();
    expect(find.text("Today's study"), findsOneWidget);
    final signs = find.byKey(const ValueKey('plan-signs'));
    expect(find.descendant(of: signs, matching: find.textContaining('김밥')), findsOneWidget);
    expect(find.descendant(of: signs, matching: find.textContaining('커피')), findsOneWidget);
    final fiveMin = find.descendant(of: find.byKey(const ValueKey('plan-time')), matching: find.text('5 min'));
    await tester.ensureVisible(fiveMin);
    await tester.pumpAndSettle();
    await tester.tap(fiveMin);
    await tester.pumpAndSettle();
    final start = find.byKey(const ValueKey('plan-start'));
    await tester.ensureVisible(start);
    await tester.tap(start);
    await tester.pumpAndSettle();

    // Studying: the clock against the goal, and the counts.
    expect(find.bySemanticsLabel('Studied 00:00 of 05:00, 05:00 left'), findsOneWidget);
    expect(find.bySemanticsLabel('To study: 0'), findsOneWidget);
    expect(find.bySemanticsLabel('Know it: 0'), findsOneWidget);

    now = now.add(const Duration(seconds: 70));
    await tester.pump(const Duration(seconds: 1));
    expect(find.bySemanticsLabel('Studied 01:10 of 05:00, 03:50 left'), findsOneWidget);

    // 학습할 간판: on the review list, counted, and the card comes back once.
    await tester.tap(find.text('Study later'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('To study: 1'), findsOneWidget);
    expect(find.text('1/3'), findsOneWidget, reason: 'the card comes back at the end');

    // The goal time: a notice; going on changes nothing.
    now = now.add(const Duration(minutes: 4));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('goal-reached')), findsOneWidget);
    await tester.tap(find.text('Keep studying'));
    await tester.pumpAndSettle();
    expect(find.text('1/3'), findsOneWidget);
    await tester.tap(find.text('I know it'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Know it: 1'), findsOneWidget);
    expect(find.byKey(const ValueKey('goal-reached')), findsNothing, reason: 'said once a session');

    // Ending here: the result as measured, the answers kept.
    now = now.add(const Duration(seconds: 20));
    await tester.pump(const Duration(seconds: 1));
    final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
    expect(container.read(sessionRecordsProvider), isEmpty);
    await tester.tap(find.byTooltip('End session'));
    await tester.pumpAndSettle();
    final r = container.read(sessionRecordsProvider).single;
    expect((r.checked, r.known, r.toStudy), (2, 1, 1));
    expect(r.goalSeconds, 300);
    expect(r.activeMs, const Duration(minutes: 5, seconds: 30).inMilliseconds);
    expect(r.reachedGoal, isTrue);
    expect(container.read(progressProvider).cards.values.where((p) => p.lastKnown == false), hasLength(1));
  });

  testWidgets('the result shows the time studied, the counts and the goal', (tester) async {
    var now = DateTime(2026, 10, 24, 9);
    await pumpApp(tester, overrides: [clockProvider.overrideWithValue(() => now)]);
    await startStudy(tester);
    now = now.add(const Duration(seconds: 30));
    await tester.tap(find.text('I know it'));
    await tester.pumpAndSettle();
    now = now.add(const Duration(seconds: 42));
    await tester.tap(find.text('I know it'));
    await tester.pumpAndSettle();
    expect(find.text('Session complete'), findsOneWidget);
    final summary = find.byKey(const ValueKey('session-time-summary'));
    await tester.ensureVisible(summary);
    expect(find.descendant(of: summary, matching: find.text('1 min 12 s')), findsOneWidget);
    expect(find.descendant(of: summary, matching: find.text('36 s')), findsOneWidget, reason: 'time per sign');
    expect(find.descendant(of: summary, matching: find.text('2 signs')), findsWidgets);
  });
}
