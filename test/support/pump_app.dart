import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sign_swipe/app.dart';
import 'package:sign_swipe/models/deck.dart';
import 'package:sign_swipe/state/providers.dart';
import 'package:sign_swipe/state/session_controller.dart';
import 'package:sign_swipe/ui/screens/brand_splash.dart';
import 'package:sign_swipe/ui/screens/session_screen.dart';
import 'package:sign_swipe/ui/screens/tabs.dart';
import 'package:sign_swipe/ui/widgets/sign_collection.dart';

import '../fakes/sample_decks.dart';

/// Starts the real app the way every widget test should: stored values in
/// a fresh in-memory store, the small [decks] catalog instead of the bundled
/// content, ports swapped through [overrides], a fixed surface, and settled.
/// [onboarded] skips the first-run screens. [splash] shows the brand splash
/// at launch (off by default); [settle] false leaves the first frames unpumped.
Future<void> pumpApp(
  WidgetTester tester, {
  bool onboarded = true,
  Map<String, Object> prefs = const {},
  List<Deck>? decks,
  List<Override> overrides = const [],
  Size size = const Size(400, 1400),
  bool splash = false,
  bool settle = true,
}) async {
  SharedPreferences.setMockInitialValues({
    if (onboarded) 'settings.v1': '{"onboarded":true,"haptics":false}',
    ...prefs,
  });
  final store = await SharedPreferences.getInstance();
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(store),
      decksProvider.overrideWith((ref) async => decks ?? sampleDecks),
      brandSplashEnabledProvider.overrideWithValue(splash),
      ...overrides,
    ],
    child: const SignSwipeApp(),
  ));
  if (settle) await tester.pumpAndSettle();
}

/// Opens today's study from home as a learner does: [button] ("Start
/// swiping" unless given), then 학습 시작 on the plan sheet.
Future<void> startStudy(WidgetTester tester, [Finder? button]) async {
  await tester.tap(button ?? find.text('Start swiping'));
  await tester.pumpAndSettle();
  final start = find.byKey(const ValueKey('plan-start'));
  await tester.ensureVisible(start);
  await tester.pumpAndSettle();
  await tester.tap(start);
  await tester.pumpAndSettle();
}

/// Opens the study tab and scrolls to the categories, under the signs by
/// difficulty. They start folded; [unfold] shows every category card.
Future<void> openCollection(WidgetTester tester, {bool unfold = true}) async {
  await tester.tap(find.byKey(const ValueKey('tab-study')));
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(
    find.byKey(const ValueKey('collection-all')),
    300,
    scrollable: find.descendant(of: find.byType(StudyTab), matching: find.byType(Scrollable)).first,
  );
  await tester.pumpAndSettle();
  if (unfold) {
    final arrow = find.byKey(const ValueKey('collection-all'));
    await tester.ensureVisible(arrow);
    await tester.pumpAndSettle();
    await tester.tap(arrow);
    await tester.pumpAndSettle();
  }
}

/// Opens the home tab and scrolls to [target] on it.
Future<void> scrollHome(WidgetTester tester, Finder target) async {
  await tester.tap(find.byKey(const ValueKey('tab-home')));
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(target, 300,
      scrollable: find.descendant(of: find.byKey(const ValueKey('home-list')), matching: find.byType(Scrollable)).first);
  await tester.pumpAndSettle();
}

/// Opens home at the collection's totals.
Future<void> openSummary(WidgetTester tester) =>
    scrollHome(tester, find.descendant(of: find.byKey(const ValueKey('home-list')), matching: find.byType(SignCollection)));

/// Opens the study tab, where the signs by difficulty are.
Future<void> openStudy(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('tab-study')));
  await tester.pumpAndSettle();
}

/// The open study session's controller.
SessionController sessionNotifier(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(SessionScreen))).read(sessionProvider.notifier);

/// The open study session.
SessionState sessionOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(SessionScreen))).read(sessionProvider)!;

/// The ids of the signs the open study session is going through.
List<String> sessionSigns(WidgetTester tester) {
  expect(find.byType(SessionScreen), findsOneWidget);
  final c = ProviderScope.containerOf(tester.element(find.byType(SessionScreen)));
  return [for (final card in c.read(sessionProvider)!.queue) card.id];
}
