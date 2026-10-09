import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sign_swipe/app.dart';
import 'package:sign_swipe/models/deck.dart';
import 'package:sign_swipe/models/sign_card.dart';
import 'package:sign_swipe/state/providers.dart';
import 'package:sign_swipe/ui/widgets/sign_tile.dart';
import 'package:sign_swipe/ui/widgets/swipe_deck.dart';

final _decks = [
  const Deck(
    id: 'food',
    title: {'en': 'Food & Cafés'},
    category: 'food',
    level: 1,
    icon: '🍜',
    cards: [
      SignCard(
        id: 'k1',
        deckId: 'food',
        textKo: '김밥',
        romanization: 'gimbap',
        meaning: {'en': 'Seaweed rice roll'},
        breakdown: [
          Morpheme(ko: '김', roman: 'gim', gloss: {'en': 'seaweed'}),
          Morpheme(ko: '밥', roman: 'bap', gloss: {'en': 'rice'}),
        ],
      ),
      SignCard(id: 'k2', deckId: 'food', textKo: '커피', romanization: 'keopi', meaning: {'en': 'Coffee'}),
    ],
  ),
];

Future<void> pumpApp(WidgetTester tester, {bool onboarded = true}) async {
  SharedPreferences.setMockInitialValues({
    if (onboarded) 'settings.v1': '{"onboarded":true,"haptics":false}',
  });
  final prefs = await SharedPreferences.getInstance();
  await tester.binding.setSurfaceSize(const Size(400, 860));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      decksProvider.overrideWith((ref) async => _decks),
    ],
    child: const SignSwipeApp(),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('onboarding leads to the home screen', (tester) async {
    await pumpApp(tester, onboarded: false);
    expect(find.text('Choose your language'), findsOneWidget);

    // Picking a language switches the app at once; switch back to English.
    await tester.tap(find.byKey(const ValueKey('lang-ja')));
    await tester.pumpAndSettle();
    expect(find.text('言語を選んでください'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('lang-en')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Read real Korean signs'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start learning'));
    await tester.pumpAndSettle();

    expect(find.text('Start swiping'), findsOneWidget);
    expect(find.text('Food & Cafés'), findsOneWidget);
  });

  testWidgets('full session: flip, swipe left (got it), Again button, results', (tester) async {
    await pumpApp(tester);
    expect(find.text('0 to review · 2 new'), findsOneWidget);

    await tester.tap(find.text('Start swiping'));
    await tester.pumpAndSettle();
    expect(find.text('0 / 2'), findsOneWidget);

    // Flip the top card and check the back.
    await tester.tap(find.byTooltip('Flip card'));
    await tester.pumpAndSettle();
    final topIsGimbap = find.text('gimbap').evaluate().isNotEmpty;
    expect(find.byTooltip('Play pronunciation'), findsOneWidget);

    // Swipe the top card left (got it) by dragging.
    await tester.drag(find.byKey(SwipeDeck.topCardKey), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text('1 / 2'), findsOneWidget);

    // Answer the other card with the button.
    await tester.tap(find.text('Again'));
    await tester.pumpAndSettle();

    // The missed card is shown once more at the end.
    expect(find.text('2 / 3'), findsOneWidget);
    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();

    expect(find.text('Session complete'), findsOneWidget);
    expect(find.text('Signs to review'), findsOneWidget);
    expect(find.widgetWithText(SignTile, topIsGimbap ? 'keopi' : 'gimbap'), findsOneWidget);

    await tester.tap(find.text('Back to home'));
    await tester.pumpAndSettle();
    expect(find.text('3/20'), findsOneWidget);
    // The streak flame is lit once today's study has started.
    final flame = tester.widget<Icon>(find.byIcon(Icons.local_fire_department));
    expect(flame.color, const Color(0xFFFF6A3D));
  });

  testWidgets('a short drag snaps back without answering', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Start swiping'));
    await tester.pumpAndSettle();

    await tester.timedDrag(find.byKey(SwipeDeck.topCardKey), const Offset(60, 0), const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(find.text('0 / 2'), findsOneWidget);
  });

  testWidgets('undo brings the last card back', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Start swiping'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();
    expect(find.text('1 / 2'), findsOneWidget);

    await tester.tap(find.byTooltip('Undo last swipe'));
    await tester.pumpAndSettle();
    expect(find.text('0 / 2'), findsOneWidget);
  });
}
