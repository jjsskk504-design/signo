import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sign_swipe/app.dart';
import 'package:sign_swipe/data/content_repository.dart';
import 'package:sign_swipe/data/progress_repository.dart';
import 'package:sign_swipe/models/deck.dart';
import 'package:sign_swipe/models/settings.dart';
import 'package:sign_swipe/models/sign_card.dart';
import 'package:sign_swipe/models/sign_scene.dart';
import 'package:sign_swipe/state/providers.dart';
import 'package:sign_swipe/state/session_controller.dart';
import 'package:sign_swipe/ui/widgets/photo_image.dart';
import 'package:sign_swipe/ui/widgets/signboard.dart';

const _sceneA = SignScene(asset: 'assets/scenes/food-keopi.jpg', width: 724, height: 539, mark: SceneMark(x: .43, y: .43, size: .13));
const _sceneB = SignScene(asset: 'assets/scenes/transit-jihacheol.jpg', width: 716, height: 539, mark: SceneMark(x: .45, y: .47, size: .14));
const _mark = ValueKey('scene-mark');
const _companion = ValueKey('scene-companion');

/// The woman cut out, as bundled.
SceneCompanion _bundledCompanion() => ContentRepository.parseCompanion(File(ContentRepository.scenesPath).readAsStringSync())!;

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
      companionProvider.overrideWith((ref) async => _bundledCompanion()),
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
    expect(find.byKey(_companion), findsNothing, reason: 'she is in the scene already');
    final markA = tester.getRect(find.byKey(_mark));

    // Got it: the next sign's scene and its own question mark.
    c.read(sessionProvider.notifier).answer(known: true, flipped: false);
    await tester.pumpAndSettle();
    expect(c.read(nextCardProvider)!.id, order[1], reason: 'the order holds after studying one');
    expect(sceneImage(_sceneA), findsNothing);
    expect(sceneImage(_sceneB), findsOneWidget);
    expect(find.byKey(_mark), findsOneWidget, reason: 'one question mark, never two');
    expect(tester.getRect(find.byKey(_mark)), isNot(markA), reason: 'placed for the new scene');

    // Then a sign without a scene: its own picture, with her cut out in
    // front of it and her question mark.
    c.read(sessionProvider.notifier).answer(known: true, flipped: false);
    await tester.pumpAndSettle();
    expect(c.read(nextCardProvider)!.id, order[2]);
    expect(sceneImage(_sceneB), findsNothing);
    expect(find.byWidgetPredicate((w) => w is Signboard && w.card.id == order[2]), findsWidgets);
    expect(find.byKey(_companion), findsOneWidget);
    expect(find.byKey(_mark), findsOneWidget, reason: 'one question mark, hers');
  });

  testWidgets('a sign photo without a scene is as large as the room beside her allows', (tester) async {
    SharedPreferences.setMockInitialValues({'settings.v1': '{"onboarded":true,"haptics":false}'});
    final prefs = await SharedPreferences.getInstance();
    final c = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      decksProvider.overrideWith((ref) async => const [
            Deck(id: 'transit', title: {'en': 'Getting Around'}, category: 'transit', level: 1, icon: '🚇', cards: [
              // A small picture (302 x 251) in the bundled photos.
              SignCard(id: 'transit-ipgu', deckId: 'transit', textKo: '입구', romanization: 'ipgu', meaning: {'en': 'Entrance'}, photo: 'transit-ipgu'),
            ]),
          ]),
      scenesProvider.overrideWith((ref) async => const {}),
      companionProvider.overrideWith((ref) async => _bundledCompanion()),
      // The bundled photo list, read straight from the file.
      photosProvider.overrideWith((ref) async => ContentRepository.parsePhotos(File(ContentRepository.photosPath).readAsStringSync())),
    ]);
    addTearDown(c.dispose);
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(UncontrolledProviderScope(container: c, child: const SignSwipeApp()));
    await tester.pumpAndSettle();

    final frame = tester.getRect(find.byWidgetPredicate((w) => w is AspectRatio && w.aspectRatio == 4 / 3).first);
    final photo = tester.getRect(find.byWidgetPredicate((w) => w is PhotoImage && w.semanticLabel != null));
    final companion = _bundledCompanion();
    final room = Rect.fromLTRB(frame.left + frame.width * companion.photoLeft, frame.top, frame.right, frame.bottom);
    // Wider than the room right of her, so it takes the room's whole width,
    // never its own pixel size.
    expect(photo.width, closeTo(room.width, 1));
    expect(photo.height, closeTo(room.width * 251 / 302, 1));
    expect(photo.center.dx, closeTo(room.center.dx, 1));
    expect(photo.center.dy, closeTo(room.center.dy, 1));
    // She stands at the frame's bottom-left corner.
    final her = tester.getRect(find.byKey(_companion));
    expect(her.bottomLeft, offsetMoreOrLessEquals(frame.bottomLeft, epsilon: 1));
    expect(her.height, closeTo(frame.height * companion.heightShare, 1));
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
