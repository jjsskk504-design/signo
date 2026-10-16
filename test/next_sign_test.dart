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
import 'package:sign_swipe/models/sign_photo.dart';
import 'package:sign_swipe/models/sign_scene.dart';
import 'package:sign_swipe/state/providers.dart';
import 'package:sign_swipe/state/session_controller.dart';
import 'package:sign_swipe/ui/widgets/photo_fill.dart';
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

  // The home card for one bundled sign without a scene: the frame, the
  // sharp photo, her, and the photo's readable areas as drawn.
  Future<({Rect frame, Rect photo, Rect her, List<Rect> areas})> homeCard(WidgetTester tester, String id) async {
    SharedPreferences.setMockInitialValues({'settings.v1': '{"onboarded":true,"haptics":false}'});
    final prefs = await SharedPreferences.getInstance();
    final photos = ContentRepository.parsePhotos(File(ContentRepository.photosPath).readAsStringSync());
    final c = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      decksProvider.overrideWith((ref) async => [
            Deck(id: 'd', title: const {'en': 'Signs'}, category: 'transit', level: 1, icon: '🚇', cards: [
              SignCard(id: id, deckId: 'd', textKo: '간판', romanization: 'ganpan', meaning: const {'en': 'Sign'}, photo: id),
            ]),
          ]),
      scenesProvider.overrideWith((ref) async => const {}),
      companionProvider.overrideWith((ref) async => _bundledCompanion()),
      // The bundled photo list, read straight from the file.
      photosProvider.overrideWith((ref) async => photos),
    ]);
    addTearDown(c.dispose);
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(UncontrolledProviderScope(container: c, child: const SignSwipeApp()));
    await tester.pumpAndSettle();
    final photo = tester.getRect(find.byWidgetPredicate((w) => w is PhotoImage && w.semanticLabel != null));
    return (
      frame: tester.getRect(find.byWidgetPredicate((w) => w is AspectRatio && w.aspectRatio == 4 / 3).first),
      photo: photo,
      her: tester.getRect(find.byKey(_companion)),
      areas: [
        for (final a in photos[id]!.areas)
          Rect.fromLTWH(photo.left + a.box.left * photo.width, photo.top + a.box.top * photo.height, a.box.width * photo.width,
              a.box.height * photo.height),
      ],
    );
  }

  testWidgets('a wide sign photo fills the card, every readable area in view, and she stands smaller in front', (tester) async {
    final companion = _bundledCompanion();
    // 377 x 251, wider than the card, with text close to both sides.
    final card = await homeCard(tester, 'transit-yeok');
    expect(card.photo.height, closeTo(card.frame.height, 1));
    expect(card.photo.left, lessThanOrEqualTo(card.frame.left + 1));
    expect(card.photo.right, greaterThanOrEqualTo(card.frame.right - 1));
    for (final area in card.areas) {
      expect(card.frame.inflate(1).contains(area.topLeft) && card.frame.inflate(1).contains(area.bottomRight), isTrue,
          reason: 'cropped, but no text cut off');
    }
    expect(card.her.bottomLeft, offsetMoreOrLessEquals(card.frame.bottomLeft, epsilon: 1));
    expect(card.her.height, closeTo(card.frame.height * companion.overHeightShare, 1));
    expect(card.areas.any(card.her.overlaps), isFalse, reason: 'she hides none of its text');
  });

  testWidgets('a photo a little narrower than the card fills it too, cropped below its text', (tester) async {
    // 치킨: 310 x 338, its sign along the top.
    final card = await homeCard(tester, 'food-chikin');
    expect(card.photo.width, closeTo(card.frame.width, 1));
    expect(card.photo.top, lessThanOrEqualTo(card.frame.top + 1));
    expect(card.photo.bottom, greaterThanOrEqualTo(card.frame.bottom - 1));
    for (final area in card.areas) {
      expect(card.frame.inflate(1).contains(area.topLeft) && card.frame.inflate(1).contains(area.bottomRight), isTrue);
    }
    expect(card.areas.any(card.her.overlaps), isFalse);
  });

  testWidgets('she shrinks to keep clear of text near the bottom-left corner', (tester) async {
    final companion = _bundledCompanion();
    // 금연: its no-smoking symbol sits low on the left.
    final card = await homeCard(tester, 'notice-geumyeon');
    expect(card.her.height, lessThan(card.frame.height * companion.overHeightShare - 1));
    expect(card.her.height, greaterThanOrEqualTo(card.frame.height * companion.minHeightShare - 1));
    expect(card.areas.any(card.her.overlaps), isFalse);
  });

  testWidgets('a photo too wide to fill the card grows as far as its text allows, at the top with her below', (tester) async {
    // 환전: 499 x 226, with text from side to side and down to its bottom-left.
    final card = await homeCard(tester, 'svc-hwanjeon');
    expect(card.photo.top, closeTo(card.frame.top, 1));
    expect(card.photo.width, greaterThan(card.frame.width + 10), reason: 'larger than the whole photo would be');
    expect(card.photo.height, lessThan(card.frame.height));
    for (final area in card.areas) {
      expect(card.frame.inflate(1).contains(area.topLeft) && card.frame.inflate(1).contains(area.bottomRight), isTrue);
    }
    expect(card.areas.any(card.her.overlaps), isFalse);
  });

  testWidgets('a tall sign photo moves right into the room beside her, as large as its text allows', (tester) async {
    final companion = _bundledCompanion();
    // 피부과: 273 x 510, its text in the top two thirds.
    final card = await homeCard(tester, 'med-pibugwa');
    final room = Rect.fromLTRB(card.frame.left + card.frame.width * companion.photoLeft, card.frame.top, card.frame.right, card.frame.bottom);
    expect(card.photo.height, closeTo(card.frame.height / PhotoFill.defaultMinShown, 1), reason: 'cropped no further than minShown');
    expect(card.photo.width, closeTo(card.photo.height * 273 / 510, 1));
    expect(card.photo.center.dx, closeTo(room.center.dx, 1));
    for (final area in card.areas) {
      expect(card.frame.inflate(1).contains(area.topLeft) && card.frame.inflate(1).contains(area.bottomRight), isTrue);
    }
    expect(card.her.bottomLeft, offsetMoreOrLessEquals(card.frame.bottomLeft, epsilon: 1));
    expect(card.her.height, closeTo(card.frame.height * companion.heightShare, 1));
  });

  test('a photo far wider than the card is cropped no further than minShown, and shown whole without fill', () {
    const photo = SignPhoto(key: 'banner', asset: 'banner.jpg', width: 900, height: 300);
    const size = Size(400, 300);
    final filled = PhotoFill.place(photo, size, fill: true);
    expect(filled.width, closeTo(400 / PhotoFill.defaultMinShown, .01));
    expect(filled.center, offsetMoreOrLessEquals(const Offset(200, 150)));
    expect(PhotoFill.place(photo, size), rectMoreOrLessEquals(Rect.fromLTWH(0, 300 / 2 - 400 / 3 / 2, 400, 400 / 3)));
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
