import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sign_swipe/app.dart';
import 'package:sign_swipe/data/progress_repository.dart';
import 'package:sign_swipe/models/deck.dart';
import 'package:sign_swipe/models/settings.dart';
import 'package:sign_swipe/models/sign_card.dart';
import 'package:sign_swipe/models/sign_scene.dart';
import 'package:sign_swipe/state/providers.dart';
import 'package:sign_swipe/state/session_controller.dart';
import 'package:sign_swipe/ui/widgets/signboard.dart';

const _sceneA = SignScene(asset: 'assets/scenes/food-keopi.jpg', width: 724, height: 539, mark: SceneMark(x: .43, y: .43, size: .13));
const _sceneB = SignScene(asset: 'assets/scenes/transit-jihacheol.jpg', width: 716, height: 539, mark: SceneMark(x: .45, y: .47, size: .14));
const _mark = ValueKey('scene-mark');

final _decks = [
  const Deck(id: 'food', title: {'en': 'Food & Cafés'}, category: 'food', level: 1, icon: '🍜', cards: [
    SignCard(id: 'k1', deckId: 'food', textKo: '김밥', romanization: 'gimbap', meaning: {'en': 'Seaweed rice roll'}),
    SignCard(id: 'k2', deckId: 'food', textKo: '커피', romanization: 'keopi', meaning: {'en': 'Coffee'}),
    SignCard(id: 'k3', deckId: 'food', textKo: '삼겹살', romanization: 'samgyeopsal', meaning: {'en': 'Pork belly'}),
  ]),
];

Finder sceneImage(SignScene scene) =>
    find.byWidgetPredicate((w) => w is Image && w.image is AssetImage && (w.image as AssetImage).assetName == scene.asset);

void main() {
  // Studying is driven through the session (no taps), the way the swipe
  // screen does it, so this runs without the Material ink shaders.
  testWidgets('the home card follows the next sign: its scene and question mark, then the next', (tester) async {
    SharedPreferences.setMockInitialValues({'settings.v1': '{"onboarded":true,"haptics":false}'});
    final prefs = await SharedPreferences.getInstance();
    final scenes = <String, SignScene>{};
    final c = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      decksProvider.overrideWith((ref) async => _decks),
      scenesProvider.overrideWith((ref) async => {...scenes}),
    ]);
    addTearDown(c.dispose);
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(UncontrolledProviderScope(container: c, child: const SignSwipeApp()));
    await tester.pumpAndSettle();

    // The order of the day: the first two signs get scenes, the third none.
    c.read(sessionProvider.notifier).start();
    final order = [for (final card in c.read(sessionProvider)!.queue) card.id];
    expect(order.first, c.read(nextCardProvider)!.id, reason: 'home shows the sign a session starts with');
    scenes[order[0]] = _sceneA;
    scenes[order[1]] = _sceneB;
    c.invalidate(scenesProvider);
    await tester.pumpAndSettle();
    expect(sceneImage(_sceneA), findsOneWidget);
    expect(find.byKey(_mark), findsOneWidget, reason: 'the question mark comes with the scene');
    final markA = tester.getRect(find.byKey(_mark));

    // Got it: the next sign's scene and its own question mark.
    c.read(sessionProvider.notifier).answer(known: true, flipped: false);
    await tester.pumpAndSettle();
    expect(c.read(nextCardProvider)!.id, order[1], reason: 'the order holds after studying one');
    expect(sceneImage(_sceneA), findsNothing);
    expect(sceneImage(_sceneB), findsOneWidget);
    expect(find.byKey(_mark), findsOneWidget, reason: 'one question mark, never two');
    expect(tester.getRect(find.byKey(_mark)), isNot(markA), reason: 'placed for the new scene');

    // Then a sign without a scene: its own picture and no question mark.
    c.read(sessionProvider.notifier).answer(known: true, flipped: false);
    await tester.pumpAndSettle();
    expect(c.read(nextCardProvider)!.id, order[2]);
    expect(sceneImage(_sceneB), findsNothing);
    expect(find.byKey(_mark), findsNothing, reason: 'no scene, no question mark');
    expect(find.byWidgetPredicate((w) => w is Signboard && w.card.id == order[2]), findsWidgets);
  });

  test('the planned queue stays the same all day and changes with the day', () {
    final cards = [for (var i = 0; i < 30; i++) SignCard(id: 'c$i', deckId: 'd${i % 3}', textKo: '가$i', romanization: 'ga', meaning: const {'en': 'x'})];
    const progress = ProgressState(cards: {}, studyDays: {}, today: DailyCounts('2026-10-10'));
    List<String> plan(DateTime t) => [
          for (final c in plannedQueue(cards: cards, progress: progress, settings: const AppSettings(), now: t)) c.id,
        ];
    final morning = plan(DateTime(2026, 10, 10, 8));
    expect(plan(DateTime(2026, 10, 10, 22)), morning);
    expect(plan(DateTime(2026, 10, 11, 8)), isNot(morning));
  });
}
