import 'dart:io';
import 'dart:ui' show FakeViewPadding;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sign_swipe/app.dart';
import 'package:sign_swipe/data/content_repository.dart';
import 'package:sign_swipe/state/providers.dart';
import 'package:sign_swipe/state/session_controller.dart';
import 'package:sign_swipe/ui/screens/brand_splash.dart';
import 'package:sign_swipe/ui/screens/session_screen.dart';
import 'package:sign_swipe/ui/widgets/card_faces.dart';
import 'package:sign_swipe/ui/widgets/photo_image.dart';

/// The study card's sign photo fills the room between the top bar and the
/// photo analysis button over the answer buttons, edge to edge, at its own
/// shape, cropped only where its sign stays whole in view, on iPhone
/// screens from the smallest to the largest (with their status bar and
/// home indicator): never stretched, and never under the controls.
void main() {
  final decks = ContentRepository.parseDecks(File(ContentRepository.assetPath).readAsStringSync());
  final photos = ContentRepository.parsePhotos(File(ContentRepository.photosPath).readAsStringSync());
  final cards = {for (final c in decks.expand((d) => d.cards)) c.id: c};

  // iPhone SE (no notch), 13/14, 15 Pro Max: points, status bar, home indicator.
  const phones = [
    ('iPhone SE', Size(375, 667), 20.0, 0.0),
    ('iPhone 14', Size(390, 844), 47.0, 34.0),
    ('iPhone 15 Pro Max', Size(430, 932), 59.0, 34.0),
  ];

  test('every photo fills the room left at its own shape, with its sign whole', () {
    final cardOf = {for (final c in cards.values) c.photo: c};
    final short = <String>{};
    for (final (_, size, top, bottom) in phones) {
      for (final insets in [EdgeInsets.only(top: top + 66, bottom: bottom + 150), EdgeInsets.only(top: top + 104, bottom: bottom + 150)]) {
        final room = CardFront.photoRoom(insets).deflateRect(Offset.zero & size);
        for (final MapEntry(:key, value: photo) in photos.entries) {
          final card = cardOf[key];
          if (card == null) continue;
          final r = CardFront.photoRect(photo, card, size, insets);
          final why = '$key on $size';
          expect(r.width / r.height, closeTo(photo.width / photo.height, .01), reason: '$why: not stretched');
          // Fills the room one way, and the other way too unless that would
          // cut its sign; then it is centred that way.
          final across = r.left <= room.left + .5 && r.right >= room.right - .5;
          final down = r.top <= room.top + .5 && r.bottom >= room.bottom - .5;
          expect(across || down, isTrue, reason: '$why: fills the room one way');
          if (!across) expect(r.center.dx, closeTo(room.center.dx, .5), reason: '$why: centred across');
          if (!down) expect(r.center.dy, closeTo(room.center.dy, .5), reason: '$why: centred up and down');
          if (!(across && down)) short.add(key);
          // The largest area showing the card's sign stays whole in the room.
          final sign = signAreas(card, photo).reduce((a, b) => a.area >= b.area ? a : b);
          final box = Rect.fromLTRB(r.left + sign.left * r.width, r.top + sign.top * r.height, r.left + sign.right * r.width, r.top + sign.bottom * r.height);
          expect(room.inflate(.5).contains(box.topLeft) && room.inflate(.5).contains(box.bottomRight), isTrue, reason: '$why: sign in view');
        }
      }
    }
    // ignore: avoid_print
    print('photos not filling the room on some phone (to keep the sign whole): ${short.length}/${cards.length} $short');
  });

  for (final (name, size, top, bottom) in phones) {
    testWidgets('$name: wide, square and tall photos sit between the top bar and the buttons', (tester) async {
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = size * 3;
      tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({'settings.v1': '{"onboarded":true,"haptics":false}'});
      final prefs = await SharedPreferences.getInstance();
      final c = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        decksProvider.overrideWith((ref) async => decks),
        photosProvider.overrideWith((ref) async => photos),
        brandSplashEnabledProvider.overrideWithValue(false),
      ]);
      addTearDown(c.dispose);
      await tester.pumpWidget(UncontrolledProviderScope(container: c, child: const SignSwipeApp()));
      await tester.pumpAndSettle();
      // 16:9, 1:1 and 2:3 sign photos.
      final study = [cards['pay-myeonse']!, cards['trv-hwanyeonghamnida']!, cards['notice-geumyeon']!];
      c.read(sessionProvider.notifier).startWith(study);
      tester.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute<void>(builder: (_) => const SessionScreen()));
      await tester.pumpAndSettle();

      for (final card in study) {
        final p = photos[card.photo]!;
        final image = find.byWidgetPredicate((w) => w is PhotoImage && w.semanticLabel != null && w.photo.key == card.photo).first;
        // What shows of the photo: clipped to its room.
        final clip = tester.renderObject<RenderClipRect>(find.ancestor(of: image, matching: find.byType(ClipRect)).first);
        final photo = tester.getRect(image).intersect(MatrixUtils.transformRect(clip.getTransformTo(null), clip.clipper!.getClip(clip.size)));
        final topBar = tester.getRect(find.byKey(const ValueKey('session-category')));
        // The analysis button on this photo's own card (not the one behind).
        final analyze = tester.getRect(find.descendant(of: find.ancestor(of: image, matching: find.byType(CardFront)).first, matching: find.byKey(const ValueKey('explore-photo'))));
        final why = '${card.id} on $name';
        expect(photo.top, greaterThanOrEqualTo(topBar.bottom), reason: '$why: below the top bar');
        expect(photo.top, greaterThanOrEqualTo(top), reason: '$why: below the status bar');
        expect(photo.bottom, lessThanOrEqualTo(analyze.top + 1), reason: '$why: above the analysis button and the answers');
        expect(photo.left, greaterThanOrEqualTo(0));
        expect(photo.right, lessThanOrEqualTo(size.width));
        final whole = tester.getRect(image);
        expect(whole.width / whole.height, closeTo(p.width / p.height, .01), reason: '$why: its own shape');
        expect(photo.center.dx, closeTo(size.width / 2, 1), reason: '$why: centred');
        expect(photo.width, closeTo(size.width, 1), reason: '$why: edge to edge');
        // Top bar to analysis button too, unless that would cut a wide
        // sign: then centred between them.
        final down = photo.top - topBar.bottom < 24 && analyze.top - photo.bottom < 12;
        final middle = (topBar.bottom + 16.5 + analyze.top - 12) / 2;
        expect(down || (photo.center.dy - middle).abs() < 12, isTrue, reason: '$why: fills down, or centred');
        c.read(sessionProvider.notifier).answer(known: true, flipped: false);
        await tester.pumpAndSettle();
      }
    });
  }
}
