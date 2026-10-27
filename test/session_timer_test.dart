import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/models/deck.dart';
import 'package:sign_swipe/models/sign_card.dart';
import 'package:sign_swipe/models/sign_photo.dart';
import 'package:sign_swipe/scan/quality/frame_analyzer.dart' show NRect;
import 'package:sign_swipe/state/providers.dart';
import 'package:sign_swipe/state/session_controller.dart';
import 'package:sign_swipe/state/wordbook.dart';
import 'package:sign_swipe/ui/screens/card_photo_page.dart';
import 'package:sign_swipe/ui/screens/session_screen.dart';

import 'support/pump_app.dart';

/// The study screen: the countdown follows the goal time chosen (none, 5,
/// 10, 15 or a custom one), runs on across cards, stops while the app is
/// away and, at zero, lets the learner go on without it or end, answering
/// nothing for them; the top row and the answer panel; a small phone.
void main() {
  var now = DateTime(2026, 10, 24, 9);

  Future<ProviderContainer> study(WidgetTester tester, {required int minutes, Size size = const Size(400, 900), List<Override> overrides = const []}) async {
    now = DateTime(2026, 10, 24, 9);
    await pumpApp(tester, overrides: [clockProvider.overrideWithValue(() => now), ...overrides], prefs: {
      'settings.v1': jsonEncode({'onboarded': true, 'haptics': false, 'goalMinutes': minutes}),
    });
    await startStudy(tester);
    expect(find.byType(SessionScreen), findsOneWidget);
    // The study screen at the size asked for, as the app sees it.
    await tester.binding.setSurfaceSize(size);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(tester.element(find.byType(SessionScreen)));
  }

  Future<void> later(WidgetTester tester, Duration d) async {
    now = now.add(d);
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('no goal time: no timer at all', (tester) async {
    await study(tester, minutes: 0);
    expect(find.byKey(const ValueKey('study-clock')), findsNothing);
    await later(tester, const Duration(minutes: 30));
    expect(find.byKey(const ValueKey('study-clock')), findsNothing);
    expect(find.byKey(const ValueKey('goal-reached')), findsNothing, reason: 'no limit');
  });

  for (final (minutes, shown) in [(5, '05:00'), (10, '10:00'), (15, '15:00'), (7, '07:00')]) {
    testWidgets('a goal of $minutes min counts down from $shown', (tester) async {
      await study(tester, minutes: minutes);
      String time() => tester.widget<Text>(find.byKey(const ValueKey('study-clock-time'))).data!;
      expect(time(), shown);
      await later(tester, const Duration(seconds: 1));
      expect(time(), '${(minutes - 1).toString().padLeft(2, '0')}:59');
    });
  }

  testWidgets('another card, a rebuild or the app going away does not restart the clock', (tester) async {
    await study(tester, minutes: 10);
    String time() => tester.widget<Text>(find.byKey(const ValueKey('study-clock-time'))).data!;
    await later(tester, const Duration(seconds: 90));
    expect(time(), '08:30');
    await tester.tap(find.text('I know it'));
    await tester.pumpAndSettle();
    expect(time(), '08:30', reason: 'the next card keeps the time');
    await tester.binding.setSurfaceSize(const Size(400, 880)); // a rebuild
    await tester.pumpAndSettle();
    expect(time(), '08:30');

    // In the background the study clock stops (the goal time counts study
    // time); back again it goes on from the time measured.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await later(tester, const Duration(minutes: 3));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await later(tester, const Duration(seconds: 10));
    expect(time(), '08:20');
  });

  testWidgets('at zero: keep going without the timer; nothing is answered for the learner', (tester) async {
    final c = await study(tester, minutes: 5);
    final xp = c.read(progressProvider).log.xp.values.fold(0, (a, b) => a + b);
    await later(tester, const Duration(minutes: 5));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('goal-reached')), findsOneWidget);
    expect(sessionOf(tester).results, isEmpty, reason: 'no sign marked known');
    expect(c.read(progressProvider).log.xp.values.fold(0, (a, b) => a + b), xp, reason: 'no XP given');
    await tester.tap(find.byKey(const ValueKey('goal-keep-going')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('study-clock')), findsNothing);
    expect(find.text('1 / 2'), findsOneWidget, reason: 'still on the same card');
    await later(tester, const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('goal-reached')), findsNothing, reason: 'asked once');
    await tester.tap(find.text('I know it'));
    await tester.pumpAndSettle();
    expect(find.text('2 / 2'), findsOneWidget);
  });

  testWidgets('at zero: end here, the answers so far saved once', (tester) async {
    final c = await study(tester, minutes: 5);
    await tester.tap(find.text('I know it'));
    await tester.pumpAndSettle();
    await later(tester, const Duration(minutes: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('goal-end')));
    await tester.pumpAndSettle();
    expect(find.text('Session complete'), findsOneWidget);
    final records = c.read(sessionRecordsProvider);
    expect(records, hasLength(1));
    expect((records.single.checked, records.single.known), (1, 1));
    expect(records.single.reachedGoal, isTrue);
    expect(c.read(progressProvider).log.everStudied, hasLength(1));
  });

  testWidgets('the top row: close, the category badge and "1 / 2" with its bar', (tester) async {
    await study(tester, minutes: 0);
    expect(find.byTooltip('End session'), findsOneWidget);
    expect(tester.widget<Text>(find.descendant(of: find.byKey(const ValueKey('session-category')), matching: find.byType(Text))).data, isNotEmpty);
    expect(find.text('1 / 2'), findsOneWidget);
    expect(find.bySemanticsLabel('Card 1 of 2'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    await tester.tap(find.text('I know it'));
    await tester.pumpAndSettle();
    expect(find.text('2 / 2'), findsOneWidget);
  });

  testWidgets('the answer panel: 이전 사진 보기 and 아는 간판 alike, 정답 보기 small, no 다시 학습하기', (tester) async {
    await study(tester, minutes: 0);
    final previous = tester.getRect(find.byKey(const ValueKey('answer-previous')));
    final known = tester.getRect(find.byKey(const ValueKey('answer-known')));
    final flip = tester.getRect(find.byKey(const ValueKey('answer-flip')));
    final star = tester.getRect(find.byKey(const ValueKey('session-star')));
    expect(previous.size, known.size, reason: 'the two main buttons alike');
    expect(previous.height, greaterThanOrEqualTo(64));
    expect(flip.height, lessThan(previous.height), reason: 'the answer is the small one');
    expect(find.text('See the previous photo'), findsOneWidget);
    expect(find.text('See the sign you just saw again'), findsOneWidget);
    expect(find.text('Study again'), findsNothing);
    expect(find.byTooltip('Go back'), findsNothing, reason: 'the back button made way for the star');
    // The star at the panel's top left, by the question, clear of the buttons.
    expect(star.left, lessThan(previous.left + 10));
    expect(star.bottom, lessThanOrEqualTo(previous.top));
    expect(star.overlaps(tester.getRect(find.text('Did you remember this sign?'))), isFalse);

    await tester.tap(find.byKey(const ValueKey('answer-flip')));
    await tester.pumpAndSettle();
    expect(sessionOf(tester).results, isEmpty, reason: 'looking at the answer answers nothing');
  });

  testWidgets('the star saves the sign on screen to my word book, and takes it out again', (tester) async {
    final c = await study(tester, minutes: 0);
    final card = sessionOf(tester).current!;
    final star = find.descendant(of: find.byKey(const ValueKey('session-star')), matching: find.byType(IconButton));
    expect(find.descendant(of: star, matching: find.byIcon(Icons.star_outline_rounded)), findsOneWidget, reason: '☆ at first');

    await tester.tap(star);
    await tester.pumpAndSettle();
    expect(c.read(wordbookProvider).map((e) => e.cardId), [card.id]);
    expect(find.descendant(of: star, matching: find.byIcon(Icons.star_rounded)), findsOneWidget, reason: '★ once saved');
    expect(sessionOf(tester).results, isEmpty, reason: 'saving answers nothing');

    await tester.tap(star);
    await tester.pumpAndSettle();
    expect(c.read(wordbookProvider), isEmpty);
    expect(find.descendant(of: star, matching: find.byIcon(Icons.star_outline_rounded)), findsOneWidget, reason: '☆ again');
  });

  testWidgets('이전 사진 보기: off on the first sign; then the sign before with its own data, and on again; nothing counted twice', (tester) async {
    final c = await study(tester, minutes: 0);
    InkWell previousInk() => tester.widget<InkWell>(find.descendant(of: find.byKey(const ValueKey('answer-previous')), matching: find.byType(InkWell)));

    // The first sign: nothing before it.
    expect(previousInk().onTap, isNull);

    final first = sessionOf(tester).current!;
    await tester.tap(find.text('I know it'));
    await tester.pumpAndSettle();
    final second = sessionOf(tester).current!;
    expect(find.text('2 / 2'), findsOneWidget);
    expect(previousInk().onTap, isNotNull);
    final xp = c.read(progressProvider).log.xp.values.fold(0, (a, b) => a + b);

    // Back to the sign just seen: its own card, the place moves, the work done stays.
    await tester.tap(find.byKey(const ValueKey('answer-previous')));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('peek-${first.id}')), findsOneWidget);
    expect(find.text('1 / 2'), findsOneWidget);
    final bar = tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    expect(bar.value, .5, reason: 'one of two done, as before');
    expect(sessionOf(tester).results, hasLength(1), reason: 'its answer stays as given');
    expect(sessionOf(tester).current!.id, second.id, reason: 'the sign to answer is still the second');
    expect(previousInk().onTap, isNull, reason: 'nothing before the first');
    // Its answer side is its own.
    await tester.tap(find.byKey(const ValueKey('answer-flip')));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byKey(ValueKey('peek-${first.id}')), matching: find.textContaining(first.textKo)), findsWidgets);
    // The star is the earlier sign's.
    await tester.tap(find.descendant(of: find.byKey(const ValueKey('session-star')), matching: find.byType(IconButton)));
    await tester.pumpAndSettle();
    expect(c.read(wordbookProvider).map((e) => e.cardId), [first.id]);

    // On again: the second sign, nothing answered by moving.
    await tester.tap(find.text('I know it'));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('peek-${first.id}')), findsNothing);
    expect(find.text('2 / 2'), findsOneWidget);
    expect(sessionOf(tester).results, hasLength(1));
    expect(c.read(progressProvider).log.xp.values.fold(0, (a, b) => a + b), xp, reason: 'no XP for looking back');
    expect(sessionOf(tester).reviewIds, {first.id}, reason: 'looked at again, once');

    // Answering it now is the second answer, and the session ends as usual.
    await tester.tap(find.text('I know it'));
    await tester.pumpAndSettle();
    expect(find.text('Session complete'), findsOneWidget);
    final records = c.read(sessionRecordsProvider);
    expect(records, hasLength(1));
    expect((records.single.checked, records.single.known), (2, 2), reason: 'each sign once');
    expect(c.read(progressProvider).log.everStudied, {first.id, second.id});
  });

  testWidgets('사진 분석하기 opens the photo analysis as before', (tester) async {
    final photo = SignPhoto(key: 'p1', asset: 'assets/photos/commons-svc-daiso.jpg', width: 400, height: 300, areas: const [
      PhotoAreaInfo(box: NRect(.2, .2, .4, .2), text: '김밥', lang: 'ko'),
    ]);
    final deck = Deck(id: 'food', title: const {'en': 'Food'}, category: 'food', level: 1, icon: '', cards: const [
      SignCard(id: 'g1', deckId: 'food', textKo: '김밥', romanization: 'gimbap', meaning: {'en': 'Gimbap'}, photo: 'p1'),
    ]);
    now = DateTime(2026, 10, 24, 9);
    await pumpApp(tester, decks: [deck], overrides: [
      clockProvider.overrideWithValue(() => now),
      photosProvider.overrideWith((ref) async => {'p1': photo}),
    ]);
    await startStudy(tester);
    final explore = find.byKey(const ValueKey('explore-photo')).hitTestable();
    expect(explore, findsOneWidget);
    // Clear of the answer panel.
    expect(tester.getRect(explore).bottom, lessThan(tester.getRect(find.byKey(const ValueKey('answer-flip'))).top));
    await tester.tap(explore);
    await tester.pumpAndSettle();
    expect(find.byType(CardPhotoPage), findsOneWidget);
    final c = ProviderScope.containerOf(tester.element(find.byType(CardPhotoPage)));
    expect(c.read(sessionProvider)!.results, isEmpty, reason: 'looking at the photo answers nothing');
    // Back to the study, on the same card.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('1 / 1'), findsOneWidget);
  });

  for (final size in const [Size(320, 568), Size(360, 640), Size(412, 915)]) {
    testWidgets('${size.width.toInt()}×${size.height.toInt()}: nothing cut off, the panel above the gesture bar', (tester) async {
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 34);
      addTearDown(tester.view.resetPadding);
      await study(tester, minutes: 10, size: size);
      expect(tester.takeException(), isNull);
      final screen = Offset.zero & size;
      for (final key in ['answer-previous', 'answer-known', 'answer-flip', 'session-star', 'study-clock', 'session-category']) {
        final r = tester.getRect(find.byKey(ValueKey(key)));
        expect(screen.contains(r.topLeft) && screen.contains(r.bottomRight - const Offset(.1, .1)), isTrue, reason: '$key on screen');
      }
      final dpr = tester.view.devicePixelRatio;
      final panelBottom = tester.getRect(find.byKey(const ValueKey('answer-known'))).bottom;
      expect(panelBottom, lessThanOrEqualTo(size.height - 34 / dpr), reason: 'clear of the gesture bar');
      // The photo keeps the middle: the space between the top row and the
      // panel is at least a third of the screen.
      final top = tester.getRect(find.byKey(const ValueKey('study-clock'))).bottom;
      final panel = tester.getRect(find.byKey(const ValueKey('session-star'))).top;
      expect(panel - top, greaterThan(size.height / 3));
    });
  }
}
