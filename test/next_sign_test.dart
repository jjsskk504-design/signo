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
  testWidgets('the home card follows the next sign: its scene, then the next; no question mark', (tester) async {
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
    expect(find.byKey(_mark), findsNothing, reason: 'no question mark any more');
    expect(find.byKey(_companion), findsNothing, reason: 'she is in the scene already');

    // Got it: the next sign's scene and its own question mark.
    c.read(sessionProvider.notifier).answer(known: true, flipped: false);
    await tester.pumpAndSettle();
    expect(c.read(nextCardProvider)!.id, order[1], reason: 'the order holds after studying one');
    expect(sceneImage(_sceneA), findsNothing);
    expect(sceneImage(_sceneB), findsOneWidget);
    expect(find.byKey(_mark), findsNothing);

    // Then a sign without a scene: its own picture, with her cut out in
    // front of it.
    c.read(sessionProvider.notifier).answer(known: true, flipped: false);
    await tester.pumpAndSettle();
    expect(c.read(nextCardProvider)!.id, order[2]);
    expect(sceneImage(_sceneB), findsNothing);
    expect(find.byWidgetPredicate((w) => w is Signboard && w.card.id == order[2]), findsWidgets);
    expect(find.byKey(_companion), findsOneWidget);
    expect(find.byKey(_mark), findsNothing);
  });

  // The home card for one bundled sign without a scene: the frame, the
  // sharp photo, her, and the photo's readable areas as drawn (those showing
  // the sign's own text in [own]).
  Future<({Rect frame, Rect photo, Rect her, List<Rect> areas, List<Rect> own, Rect words, Rect arrow, Rect? scan})> homeCard(
      WidgetTester tester, String id,
      {Size size = const Size(420, 1400)}) async {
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
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(UncontrolledProviderScope(container: c, child: const SignSwipeApp()));
    await tester.pumpAndSettle();
    final scan = find.byKey(const ValueKey('today-scan-frame'));
    final photo = tester.getRect(find.byWidgetPredicate((w) => w is PhotoImage && w.semanticLabel != null));
    Rect drawn(NRect box) =>
        Rect.fromLTWH(photo.left + box.left * photo.width, photo.top + box.top * photo.height, box.width * photo.width, box.height * photo.height);
    return (
      frame: tester.getRect(find.byKey(const ValueKey('today-frame'))),
      photo: photo,
      her: tester.getRect(find.byKey(_companion)),
      areas: [for (final a in photos[sign.photo]!.areas) drawn(a.box)],
      own: [for (final box in signAreas(sign, photos[sign.photo]!)) drawn(box)],
      words: tester.getRect(find.byKey(const ValueKey('today-words'))),
      arrow: tester.getRect(find.byKey(const ValueKey('today-arrow'))),
      scan: scan.evaluate().isEmpty ? null : tester.getRect(scan),
    );
  }

  // Her face and head: the top of her picture down to her chin.
  Rect faceOf(Rect her) => Rect.fromLTWH(her.left, her.top, her.width, her.height * _bundledCompanion().chin);

  bool inside(Rect frame, Rect area) => frame.inflate(1).contains(area.topLeft) && frame.inflate(1).contains(area.bottomRight);
  bool fills(Rect frame, Rect photo) =>
      photo.left <= frame.left + 1 && photo.top <= frame.top + 1 && photo.right >= frame.right - 1 && photo.bottom >= frame.bottom - 1;

  testWidgets('a wide sign photo fills the card with its own sign in view, and she stands smaller in front', (tester) async {
    final companion = _bundledCompanion();
    // 역: 377 x 251, wider than the card, with text close to both sides.
    final card = await homeCard(tester, 'transit-yeok');
    expect(fills(card.frame, card.photo), isTrue);
    expect(card.photo.height, closeTo(card.frame.height, 1));
    for (final own in card.own) {
      expect(inside(card.frame, own), isTrue, reason: 'cropped, but the sign itself whole');
    }
    expect(card.her.left, closeTo(card.frame.left, 1), reason: 'at the left, raised no higher than keeps her face over the words');
    expect(card.her.height, lessThanOrEqualTo(card.frame.height * companion.overHeightShare + 1));
    expect(card.own.any(card.her.overlaps), isFalse, reason: 'she hides none of the sign');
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
    expect(card.her.height, greaterThanOrEqualTo(card.frame.height * companion.minHeightShare * .75 - 1));
    // Her face stays above the words first; here that leaves her no place
    // clear of the symbol, so she is at her least size.
    expect(card.words.overlaps(faceOf(card.her)), isFalse);
  });

  testWidgets('a photo with text from side to side fills the card around its own sign, the rest of its text may go', (tester) async {
    // 환전: 499 x 226; the big 환전 sign is kept, the window list need not be.
    final card = await homeCard(tester, 'svc-hwanjeon');
    expect(fills(card.frame, card.photo), isTrue);
    final sign = card.own.reduce((a, b) => a.width * a.height >= b.width * b.height ? a : b);
    expect(inside(card.frame, sign), isTrue);
    expect(card.areas.any((a) => !inside(card.frame, a)), isTrue, reason: 'cropped past the other text to fill');
  });

  testWidgets('a tall sign photo is cropped to its sign to fill the card', (tester) async {
    // 피부과: 273 x 510, the shop sign along the top, a list on the window.
    final card = await homeCard(tester, 'med-pibugwa');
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
    expect(card.words.overlaps(faceOf(card.her)), isFalse, reason: 'her face above the words');
  });

  for (final id in ['transit-yeok', 'food-chikin', 'notice-geumyeon', 'svc-hwanjeon']) {
    testWidgets('$id: scan corners round the board where it is known, words and arrow clear of her face and of each other', (tester) async {
      final card = await homeCard(tester, id);
      final photos = ContentRepository.parsePhotos(File(ContentRepository.photosPath).readAsStringSync());
      final board = photos[id]!.board;
      expect(card.scan == null, board == null, reason: 'corners only where the board is known');
      if (card.scan != null) {
        for (final own in card.own) {
          expect(card.scan!.inflate(1).contains(own.center), isTrue, reason: 'round the sign itself');
        }
      }
      expect(card.her.left, closeTo(card.frame.left, 1), reason: 'she stays at the left');
      expect(card.words.overlaps(faceOf(card.her)), isFalse, reason: 'the words keep clear of her face');
      expect(card.words.overlaps(card.arrow), isFalse, reason: 'the arrow has its own room');
      expect(card.arrow.right, lessThanOrEqualTo(card.frame.right));
    });
  }

  testWidgets('a small phone: the words still fit below her face and beside the arrow, nothing overflows', (tester) async {
    final card = await homeCard(tester, 'transit-yeok', size: const Size(320, 1200));
    expect(card.words.overlaps(faceOf(card.her)), isFalse);
    expect(card.words.overlaps(card.arrow), isFalse);
    expect(card.words.right, lessThanOrEqualTo(card.frame.right));
    expect(tester.takeException(), isNull);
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
  // The card's layout as designed: lime scan corners on the whole board,
  // the words at the bottom left clear of her face and of the arrow.
  group('today card layout', () {
    for (final size in const [Size(420, 1400), Size(340, 1400)]) {
      testWidgets('계단 at ${size.width.toInt()} wide: corners on the board, words bottom left, nothing overlapping', (tester) async {
        final card = await homeCard(tester, 'trv-gyedan', size: size);
        final photos = ContentRepository.parsePhotos(File(ContentRepository.photosPath).readAsStringSync());
        final b = photos['trv-gyedan']!.board!;
        final board = Rect.fromLTWH(card.photo.left + b.left * card.photo.width, card.photo.top + b.top * card.photo.height,
            b.width * card.photo.width, b.height * card.photo.height);
        expect(card.scan, isNotNull);
        expect(card.scan!.inflate(1).contains(board.topLeft) && card.scan!.inflate(1).contains(board.bottomRight), isTrue,
            reason: 'the corners go round the whole board');
        expect(card.scan!.width, lessThan(board.width + 30), reason: 'and hug it');
        expect(card.frame.contains(card.scan!.topLeft) && card.frame.contains(card.scan!.bottomRight), isTrue, reason: 'inside the card');

        expect(card.words.left, closeTo(card.frame.left + 18, 1), reason: "the words start at the card's margin");
        expect(card.words.right, lessThanOrEqualTo(card.arrow.left), reason: 'clear of the arrow');
        expect(card.words.overlaps(faceOf(card.her)), isFalse, reason: 'not over her face or head');
        expect(card.arrow.right, lessThanOrEqualTo(card.frame.right - 10));
        expect(card.arrow.bottom, lessThanOrEqualTo(card.frame.bottom - 10));
        expect(card.arrow.width, card.arrow.height);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a photo whose board is not known shows no corners rather than a frame round the letters', (tester) async {
      final card = await homeCard(tester, 'food-naengmyeon');
      expect(card.scan, isNull);
    });
  });
}
