import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sign_swipe/data/content_repository.dart';
import 'package:sign_swipe/domain/study_stats.dart';
import 'package:sign_swipe/state/providers.dart';
import 'package:sign_swipe/state/session_controller.dart';
import 'package:sign_swipe/ui/screens/study_plan_sheet.dart';
import 'package:sign_swipe/ui/widgets/difficulty_library.dart';

/// Each sign photo belongs to one card, so no difficulty shows a photo
/// another one has (even under another file name); the difficulties are
/// even and follow how hard the word is to read; and a difficulty's study
/// stays in that difficulty: its session, looking back, and keeping going.
void main() {
  final decks = ContentRepository.parseDecks(File(ContentRepository.assetPath).readAsStringSync());
  final photos = ContentRepository.parsePhotos(File(ContentRepository.photosPath).readAsStringSync());
  final cards = decks.expand((d) => d.cards).toList();

  test('every card has its own id and its own photo', () {
    expect(cards.map((c) => c.id).toSet(), hasLength(cards.length));
    final byPhoto = <String, List<String>>{};
    for (final c in cards) {
      byPhoto.putIfAbsent(c.photo!, () => []).add(c.id);
    }
    expect({for (final e in byPhoto.entries) if (e.value.length > 1) e.key: e.value}, isEmpty, reason: 'a photo under two cards');
  });

  test('no two photos show the same picture, whatever their file names', () {
    // A difference hash of each picture: 64 bits of light and dark.
    BigInt hash(String asset) {
      final g = img.grayscale(img.copyResize(img.decodeImage(File(asset).readAsBytesSync())!, width: 9, height: 8, interpolation: img.Interpolation.average));
      var h = BigInt.zero;
      for (var y = 0; y < 8; y++) {
        for (var x = 0; x < 8; x++) {
          h = (h << 1) | (g.getPixel(x, y).r < g.getPixel(x + 1, y).r ? BigInt.one : BigInt.zero);
        }
      }
      return h;
    }

    final used = {for (final c in cards) c.photo!};
    final hashes = {for (final k in used) k: hash(photos[k]!.asset!)};
    final keys = hashes.keys.toList();
    final near = <String>[];
    for (var i = 0; i < keys.length; i++) {
      for (var j = i + 1; j < keys.length; j++) {
        final bits = (hashes[keys[i]]! ^ hashes[keys[j]]!).toRadixString(2).replaceAll('0', '').length;
        if (bits <= 10) near.add('${keys[i]} ~ ${keys[j]} ($bits)');
      }
    }
    expect(near, isEmpty);
  });

  test('the three difficulties are even, and easier ones have bigger letters', () {
    final counts = {for (final d in SignDifficulty.values) d: cards.where((c) => SignDifficulty.ofLevel(c.level) == d).length};
    final sizes = counts.values.toList();
    expect(sizes.reduce((a, b) => a > b ? a : b) - sizes.reduce((a, b) => a < b ? a : b), lessThanOrEqualTo(1), reason: '$counts');
    // The word's letter size on its photo, as tool/photo_levels.mjs measures it.
    String plain(String s) => s.replaceAll(RegExp(r'\s'), '');
    double letters(String id) {
      final c = cards.firstWhere((c) => c.id == id);
      final p = photos[c.photo]!;
      final own = p.areas.where((a) => a.text != null && plain(a.text!).contains(plain(c.textKo)));
      final box = own.reduce((a, b) => a.box.area >= b.box.area ? a : b).box;
      final short = (box.width * p.width) < (box.height * p.height) ? box.width * p.width : box.height * p.height;
      return short / (p.width > p.height ? p.width : p.height);
    }

    double median(SignDifficulty d) {
      final v = [for (final c in cards) if (SignDifficulty.ofLevel(c.level) == d) letters(c.id)]..sort();
      return v[v.length ~/ 2];
    }

    expect(median(SignDifficulty.easy), greaterThan(median(SignDifficulty.medium)));
    expect(median(SignDifficulty.medium), greaterThan(median(SignDifficulty.hard)));
    // ignore: avoid_print
    print('cards by difficulty: ${counts.map((d, n) => MapEntry(d.name, n))}; photos: ${cards.map((c) => c.photo).toSet().length}');
  });

  testWidgets("a difficulty's study, looking back and keeping going stay in that difficulty", (tester) async {
    SharedPreferences.setMockInitialValues({'settings.v1': jsonEncode({'onboarded': true, 'haptics': false, 'sessionSize': 5})});
    final prefs = await SharedPreferences.getInstance();
    final c = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      decksProvider.overrideWith((ref) async => decks),
      photosProvider.overrideWith((ref) async => photos),
    ]);
    addTearDown(c.dispose);
    await c.read(decksProvider.future);
    late WidgetRef widgetRef;
    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MaterialApp(home: Consumer(builder: (context, ref, _) {
        widgetRef = ref;
        return const SizedBox();
      })),
    ));

    for (final d in SignDifficulty.values) {
      final level = c.read(difficultyStatsProvider).firstWhere((s) => s.difficulty == d);
      final ids = {for (final card in level.cards) card.id};
      startFocusedStudy(tester.element(find.byType(SizedBox)), widgetRef, level.cards);
      await tester.pump();
      final seen = <String>{};
      // Three sessions in a row: the focused one, then "계속 학습하기" twice.
      for (var round = 0; round < 3; round++) {
        final s = c.read(sessionProvider)!;
        expect(s.scope, ids, reason: '${d.name}: the session keeps to its signs');
        while (c.read(sessionProvider)!.queue.isNotEmpty) {
          final card = c.read(sessionProvider)!.queue.first;
          expect(ids, contains(card.id), reason: '${d.name}: ${card.id} is level ${card.level}');
          seen.add(card.id);
          c.read(sessionProvider.notifier).answer(known: true, flipped: false);
          // "이전 사진 보기" looks at the one just answered: the same level.
          final back = c.read(sessionProvider)!.history.last.result.card;
          expect(ids, contains(back.id));
        }
        if (!c.read(sessionProvider.notifier).keepGoing()) break;
      }
      expect(seen, isNotEmpty);
      // Back to the home screen's route for the next difficulty.
      tester.state<NavigatorState>(find.byType(Navigator)).popUntil((r) => r.isFirst);
      await tester.pump();
    }
  });
}
