import 'dart:io';

import 'package:flutter/material.dart';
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

/// The study card shows the whole sign photo (never cropped or stretched)
/// as large as the room between the top bar and the photo analysis button
/// allows, edge to edge, sitting right on the analysis button over the
/// answer panel: no empty band between the photo and the buttons, on iPhone
/// screens from the smallest to the largest (with their status bar and home
/// indicator), with or without the romanization hint.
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

  test('every photo shows whole, as large as fits, right above the analysis button', () {
    for (final (_, size, top, bottom) in phones) {
      for (final insets in [EdgeInsets.only(top: top + 66, bottom: bottom + 150), EdgeInsets.only(top: top + 104, bottom: bottom + 150)]) {
        for (final hint in [false, true]) {
          final room = CardFront.photoRoom(insets, hint: hint).deflateRect(Offset.zero & size);
          for (final MapEntry(:key, value: photo) in photos.entries) {
            final r = CardFront.photoRect(photo, size, insets, hint: hint);
            final why = '$key on $size';
            expect(r.left >= room.left - .5 && r.top >= room.top - .5 && r.right <= room.right + .5 && r.bottom <= room.bottom + .5, isTrue, reason: '$why: whole, inside');
            expect(r.width / r.height, closeTo(photo.width / photo.height, .01), reason: '$why: not stretched');
            expect((r.width - room.width).abs() < .5 || (r.height - room.height).abs() < .5, isTrue, reason: '$why: as big as the room allows');
            expect(r.center.dx, closeTo(room.center.dx, .5), reason: '$why: centred across');
            expect(r.bottom, closeTo(room.bottom, .5), reason: '$why: on the analysis button');
          }
        }
      }
    }
  });

  for (final (name, size, top, bottom) in phones) {
    for (final hint in [false, true]) {
      testWidgets('$name${hint ? ' with the romanization hint' : ''}: wide, square and tall photos sit right on the buttons', (tester) async {
        tester.view.devicePixelRatio = 3;
        tester.view.physicalSize = size * 3;
        tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
        addTearDown(tester.view.reset);
        SharedPreferences.setMockInitialValues({'settings.v1': '{"onboarded":true,"haptics":false,"showRomanHint":$hint}'});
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
          final photo = tester.getRect(image);
          final topBar = tester.getRect(find.byKey(const ValueKey('session-category')));
          // The analysis button (and hint) on this photo's own card, not the one behind.
          final front = find.ancestor(of: image, matching: find.byType(CardFront)).first;
          final analyze = tester.getRect(find.descendant(of: front, matching: find.byKey(const ValueKey('explore-photo'))));
          final hintText = find.descendant(of: front, matching: find.text(card.romanization));
          final previous = tester.getRect(find.byKey(const ValueKey('answer-previous')));
          final known = tester.getRect(find.byKey(const ValueKey('answer-known')));
          final why = '${card.id} on $name';
          expect(photo.top, greaterThanOrEqualTo(topBar.bottom), reason: '$why: below the top bar');
          expect(photo.top, greaterThanOrEqualTo(top), reason: '$why: below the status bar');
          expect(photo.left, greaterThanOrEqualTo(-.5), reason: '$why: whole');
          expect(photo.right, lessThanOrEqualTo(size.width + .5), reason: '$why: whole');
          expect(photo.width / photo.height, closeTo(p.width / p.height, .01), reason: '$why: its own shape');
          expect(photo.center.dx, closeTo(size.width / 2, 1), reason: '$why: centred');
          // Right on the analysis button: no band between them.
          expect(analyze.top - photo.bottom, inInclusiveRange(0, 10), reason: '$why: right above the analysis button');
          // The buttons stay on screen, apart, and above the home indicator.
          if (hint) expect(tester.getRect(hintText).bottom, lessThanOrEqualTo(previous.top), reason: '$why: hint above the answers');
          expect(analyze.bottom, lessThanOrEqualTo(previous.top), reason: '$why: analysis button above the answers');
          expect(previous.bottom, lessThanOrEqualTo(size.height - bottom), reason: '$why: answers on screen');
          expect(known.bottom, lessThanOrEqualTo(size.height - bottom), reason: '$why: answers on screen');
          // ignore: avoid_print
          print('$why${hint ? ' (hint)' : ''}: photo ${photo.top.round()}–${photo.bottom.round()}, analysis button from ${analyze.top.round()}, answers from ${previous.top.round()}');
          c.read(sessionProvider.notifier).answer(known: true, flipped: false);
          await tester.pumpAndSettle();
        }
      });
    }
  }
}
