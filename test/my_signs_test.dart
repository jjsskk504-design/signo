import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sign_swipe/data/my_signs_repository.dart';
import 'package:sign_swipe/models/deck.dart';
import 'package:sign_swipe/models/sign_card.dart';
import 'package:sign_swipe/models/sign_photo.dart';
import 'package:sign_swipe/scan/quality/frame_analyzer.dart';
import 'package:sign_swipe/state/providers.dart';
import 'package:sign_swipe/ui/screens/card_detail_page.dart';
import 'package:sign_swipe/ui/screens/deck_page.dart';
import 'package:sign_swipe/ui/widgets/sign_tile.dart';

SignCard card(String id, String ko, String roman, Map<String, String> meaning, {String deck = 'food'}) =>
    SignCard(id: id, deckId: deck, textKo: ko, romanization: roman, meaning: meaning);

final official = [
  card('a', '김밥', 'gimbap', {'en': 'Seaweed rice roll', 'ja': 'キンパ'}),
  card('b', '김밥천국', 'gimbapcheonguk', {'en': 'Gimbap Heaven'}),
  card('c', '출구', 'chulgu', {'en': 'Exit', 'ja': '出口'}),
  card('d', '비상구', 'bisanggu', {'en': 'Emergency exit'}),
];

MySign mySign(String id, {String photoKey = 'my-photo-1'}) => MySign(
      card: card(id, '누리약국', 'nuriyakguk', {'en': 'Nuri Pharmacy'}, deck: MySignsRepository.deckId)
          .copyWith()
          ._withPhoto(photoKey),
      photo: SignPhoto(
        key: photoKey,
        file: '/nowhere/$photoKey.jpg',
        width: 1200,
        height: 1600,
        areas: const [PhotoAreaInfo(box: NRect(.1, .2, .3, .1), text: '누리약국', lang: 'ko')],
      ),
      created: DateTime(2026, 10, 8),
    );

extension on SignCard {
  SignCard _withPhoto(String key) => SignCard(
        id: id,
        deckId: deckId,
        textKo: textKo,
        romanization: romanization,
        meaning: meaning,
        photo: key,
      );
}

Future<ProviderContainer> container({Map<String, Object> prefs = const {}}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final p = await SharedPreferences.getInstance();
  final c = ProviderContainer(overrides: [
    sharedPreferencesProvider.overrideWithValue(p),
    decksProvider.overrideWith((ref) async => [Deck(id: 'food', title: const {'en': 'Food'}, category: 'food', level: 1, icon: '🍜', cards: official)]),
  ]);
  addTearDown(c.dispose);
  await c.read(decksProvider.future);
  return c;
}

void main() {
  group('search', () {
    test('Korean matches first, exact before partial, spaces ignored', () {
      final hits = searchSigns(official, '김밥', 'en');
      expect(hits.map((c) => c.id), ['a', 'b']);
      expect(searchSigns(official, '김 밥', 'en').first.id, 'a');
    });

    test('finds romanization and meanings in the app language or English', () {
      expect(searchSigns(official, 'chul', 'en').single.id, 'c');
      expect(searchSigns(official, '出口', 'ja').single.id, 'c');
      expect(searchSigns(official, 'exit', 'ja').map((c) => c.id), ['c', 'd']);
      expect(searchSigns(official, '   ', 'en'), isEmpty);
      expect(searchSigns(official, 'pizza', 'en'), isEmpty);
    });
  });

  group('My Signs', () {
    test('survive a restart with their photo and areas', () async {
      final c = await container();
      c.read(mySignsProvider.notifier).add(mySign('my-1'));
      final saved = (await SharedPreferences.getInstance()).getString('mySigns.v1')!;

      final again = await container(prefs: {'mySigns.v1': saved});
      final signs = again.read(mySignsProvider);
      expect(signs.single.card.textKo, '누리약국');
      expect(signs.single.card.deckId, MySignsRepository.deckId);
      expect(signs.single.photo!.areas.single.text, '누리약국');
      expect(again.read(photoProvider('my-photo-1'))!.file, '/nowhere/my-photo-1.jpg');
    });

    test('know a sign already saved, so it is not saved twice', () async {
      final c = await container();
      final n = c.read(mySignsProvider.notifier);
      expect(n.hasText('누리약국'), isFalse);
      n.add(mySign('my-1'));
      expect(n.hasText('누리약국'), isTrue);
      expect(n.hasText(' 누리약국 '), isTrue, reason: 'as typed in the editor');
      expect(n.hasText('누리'), isFalse);
      n.remove('my-1');
      expect(n.hasText('누리약국'), isFalse, reason: 'free to save again once deleted');
    });

    test('join the study pool and the My Signs deck', () async {
      final c = await container();
      c.read(mySignsProvider.notifier).add(mySign('my-1'));
      expect(c.read(allCardsProvider).map((x) => x.id), contains('my-1'));
      expect(c.read(myDeckProvider).cards.single.id, 'my-1');
    });

    test('editing keeps the photo; deleting forgets the review history', () async {
      final c = await container();
      final n = c.read(mySignsProvider.notifier)..add(mySign('my-1'));
      final card0 = c.read(mySignsProvider).single.card;
      n.update(card0.copyWith(meaning: {'en': 'Pharmacy'}));
      expect(c.read(mySignsProvider).single.card.meaning['en'], 'Pharmacy');
      expect(c.read(mySignsProvider).single.card.photo, 'my-photo-1');

      c.read(progressProvider.notifier).record(card0, known: true, flipped: false);
      expect(c.read(progressProvider).cards, contains('my-1'));
      n.remove('my-1');
      expect(c.read(mySignsProvider), isEmpty);
      expect(c.read(progressProvider).cards, isNot(contains('my-1')));
    });

    test('a broken store loads as empty instead of crashing', () async {
      final c = await container(prefs: {'mySigns.v1': '{oops'});
      expect(c.read(mySignsProvider), isEmpty);
    });
  });

  testWidgets('deck page lists signs and opens a sign', (tester) async {
    SharedPreferences.setMockInitialValues({});
    // Room for all four rows (the Korean name has a line of its own).
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final p = await SharedPreferences.getInstance();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(p),
        decksProvider.overrideWith((ref) async => [Deck(id: 'food', title: const {'en': 'Food'}, category: 'food', level: 1, icon: '🍜', cards: official)]),
      ],
      child: const MaterialApp(home: DeckPage(deckId: 'food')),
    ));
    await tester.pumpAndSettle();
    expect(find.text('4 signs'), findsOneWidget);
    expect(find.text('Study this deck'), findsOneWidget);
    expect(find.text('New'), findsNWidgets(4));

    await tester.tap(find.widgetWithText(SignTile, 'Exit'));
    await tester.pumpAndSettle();
    expect(find.byType(CardDetailPage), findsOneWidget);
    expect(find.text('Exit'), findsOneWidget);
    expect(find.text('Not studied yet'), findsOneWidget);
    expect(find.byTooltip('Delete'), findsNothing); // only My Signs can be deleted
  });
}
