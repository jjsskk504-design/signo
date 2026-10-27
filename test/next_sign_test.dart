import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sign_swipe/app.dart';
import 'package:sign_swipe/ui/screens/brand_splash.dart';
import 'package:sign_swipe/data/content_repository.dart';
import 'package:sign_swipe/data/progress_repository.dart';
import 'package:sign_swipe/models/deck.dart';
import 'package:sign_swipe/models/settings.dart';
import 'package:sign_swipe/models/sign_card.dart';
import 'package:sign_swipe/models/sign_photo.dart';
import 'package:sign_swipe/models/sign_scene.dart';
import 'package:sign_swipe/state/providers.dart';
import 'package:sign_swipe/state/session_controller.dart';
import 'package:sign_swipe/scan/quality/frame_analyzer.dart' show NRect;
import 'package:sign_swipe/ui/screens/home_screen.dart' show companionLayout;
import 'package:sign_swipe/ui/widgets/card_faces.dart' show signAreas;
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
      brandSplashEnabledProvider.overrideWithValue(false),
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

  testWidgets('a scene covers the whole home card from its top edge, at phone and desktop widths', (tester) async {
    for (final width in [320.0, 375.0, 390.0, 430.0, 800.0]) {
      SharedPreferences.setMockInitialValues({'settings.v1': '{"onboarded":true,"haptics":false}'});
      final prefs = await SharedPreferences.getInstance();
      final c = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        decksProvider.overrideWith((ref) async => _decks),
        brandSplashEnabledProvider.overrideWithValue(false),
        scenesProvider.overrideWith((ref) async => {for (final card in _decks.first.cards) card.id: _sceneA}),
        companionProvider.overrideWith((ref) async => _bundledCompanion()),
      ]);
      await tester.binding.setSurfaceSize(Size(width, 1400));
      await tester.pumpWidget(UncontrolledProviderScope(container: c, child: const SignSwipeApp()));
      await tester.pumpAndSettle();

      final frame = tester.getRect(find.byKey(const ValueKey('today-frame')));
      final picture = tester.getRect(sceneImage(_sceneA));
      expect(picture.top, closeTo(frame.top, .5), reason: '$width: no band above the picture');
      expect(picture.bottom, greaterThanOrEqualTo(frame.bottom - .5), reason: '$width: none below');
      expect(picture.left, lessThanOrEqualTo(frame.left + .5), reason: '$width');
      expect(picture.right, greaterThanOrEqualTo(frame.right - .5), reason: '$width');
      expect(picture.width / picture.height, closeTo(_sceneA.aspectRatio, .01), reason: '$width: not stretched');
      final mark = tester.getRect(find.byKey(_mark));
      expect(frame.contains(mark.center), isTrue, reason: '$width: the question mark stays in the card');
      expect((mark.center.dx - picture.left) / picture.width, closeTo(_sceneA.mark!.x, .01), reason: '$width: on its spot of the picture');

      await tester.pumpWidget(const SizedBox());
      c.dispose();
    }
    await tester.binding.setSurfaceSize(null);
  });

  // The home card for one bundled sign without a scene: the frame, the
  // sharp photo, her, and the photo's readable areas as drawn (those showing
  // the sign's own text in [own]).
  Future<({Rect frame, Rect photo, Rect her, List<Rect> areas, List<Rect> own})> homeCard(WidgetTester tester, String id) async {
    SharedPreferences.setMockInitialValues({'settings.v1': '{"onboarded":true,"haptics":false}'});
    final prefs = await SharedPreferences.getInstance();
    final photos = ContentRepository.parsePhotos(File(ContentRepository.photosPath).readAsStringSync());
    final real = ContentRepository.parseDecks(File(ContentRepository.assetPath).readAsStringSync())
        .expand((d) => d.cards)
        .firstWhere((c) => c.id == id);
    final sign = SignCard(id: id, deckId: 'd', textKo: real.textKo, romanization: real.romanization, meaning: real.meaning, photo: real.photo);
    final c = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      decksProvider.overrideWith((ref) async => [
            Deck(id: 'd', title: const {'en': 'Signs'}, category: 'transit', level: 1, icon: '🚇', cards: [sign]),
          ]),
      brandSplashEnabledProvider.overrideWithValue(false),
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
    Rect drawn(NRect box) =>
        Rect.fromLTWH(photo.left + box.left * photo.width, photo.top + box.top * photo.height, box.width * photo.width, box.height * photo.height);
    return (
      frame: tester.getRect(find.byKey(const ValueKey('today-frame'))),
      photo: photo,
      her: tester.getRect(find.byKey(_companion)),
      areas: [for (final a in photos[sign.photo]!.areas) drawn(a.box)],
      own: [for (final box in signAreas(sign, photos[sign.photo]!)) drawn(box)],
    );
  }

  bool inside(Rect frame, Rect area) => frame.inflate(1).contains(area.topLeft) && frame.inflate(1).contains(area.bottomRight);
  bool fills(Rect frame, Rect photo) =>
      photo.left <= frame.left + 1 && photo.top <= frame.top + 1 && photo.right >= frame.right - 1 && photo.bottom >= frame.bottom - 1;

  testWidgets('a wide sign photo fills the card with its own sign in view, and she stands smaller in front', (tester) async {
    final companion = _bundledCompanion();
    // 역: the 동대구역 station sign, 4:3, wider than the card, with text close to both sides.
    final card = await homeCard(tester, 'transit-yeok');
    expect(fills(card.frame, card.photo), isTrue);
    expect(card.photo.height, closeTo(card.frame.height, 1));
    for (final own in card.own) {
      expect(inside(card.frame, own), isTrue, reason: 'cropped, but the sign itself whole');
    }
    expect(card.her.bottomLeft, offsetMoreOrLessEquals(card.frame.bottomLeft, epsilon: 1));
    expect(card.her.height, lessThanOrEqualTo(card.frame.height * companion.overHeightShare + 1));
    expect(card.own.any(card.her.overlaps), isFalse, reason: 'she hides none of the sign');
  });

  testWidgets('a photo a little narrower than the card fills it too, cropped below its text', (tester) async {
    // 환영합니다: the 춘천중앙시장 gate, 1:1, its words along the top.
    final card = await homeCard(tester, 'trv-hwanyeonghamnida');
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
    // 주의: the 계단주의 sign, its warning symbol low on the left.
    final card = await homeCard(tester, 'notice-juui');
    expect(card.her.height, lessThan(card.frame.height * companion.overHeightShare - 1));
    expect(card.her.height, greaterThanOrEqualTo(card.frame.height * companion.minHeightShare * .75 - 1));
    expect(card.areas.any(card.her.overlaps), isFalse);
  });

  testWidgets('a photo with text from side to side fills the card around its own sign, the rest of its text may go', (tester) async {
    // 맥도날드: 16:9; the big 맥도날드 sign is kept, the posters at the sides need not be.
    final card = await homeCard(tester, 'food-mcdonalds');
    expect(fills(card.frame, card.photo), isTrue);
    final sign = card.own.reduce((a, b) => a.width * a.height >= b.width * b.height ? a : b);
    expect(inside(card.frame, sign), isTrue);
    expect(card.areas.any((a) => !inside(card.frame, a)), isTrue, reason: 'cropped past the other text to fill');
  });

  testWidgets('a tall sign photo is cropped to its sign to fill the card', (tester) async {
    // 금연: the 금연건물 notice, 2:3, its title in the middle, small print below.
    final card = await homeCard(tester, 'notice-geumyeon');
    expect(fills(card.frame, card.photo), isTrue);
    final sign = card.own.reduce((a, b) => a.width * a.height >= b.width * b.height ? a : b);
    expect(inside(card.frame, sign), isTrue);
  });

  testWidgets('a sign too long to fit goes to the top, its text whole, and the card goes on in the sign\'s own colour', (tester) async {
    // 화장실: a 1280 x 450 flat green sign whose word alone is wider than a 4:3 crop.
    final card = await homeCard(tester, 'notice-hwajangsil');
    expect(card.photo.top, closeTo(card.frame.top, 1));
    expect(card.photo.height, lessThan(card.frame.height));
    for (final own in card.own) {
      expect(inside(card.frame, own), isTrue);
    }
    expect(find.byWidgetPredicate((w) => w is ColoredBox && w.color == const Color(0xFF15573D)), findsOneWidget);
    expect(card.own.any(card.her.overlaps), isFalse, reason: 'she stands below the word');
  });

  test('a tall photo whose text runs top to bottom stands whole beside her', () {
    final companion = _bundledCompanion();
    const photo = SignPhoto(key: 'banner', asset: 'banner.jpg', width: 300, height: 600, areas: [
      PhotoAreaInfo(box: NRect(.1, .05, .8, .9), text: '세로간판'),
    ]);
    const size = Size(400, 300);
    final layout = companionLayout(companion, photo, size, keep: [
      [photo.areas.single.box],
    ]);
    expect(layout.room, EdgeInsets.only(left: size.width * companion.photoLeft));
    expect(layout.height, closeTo(size.height * companion.heightShare, .01));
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
