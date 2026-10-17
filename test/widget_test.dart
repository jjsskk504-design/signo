import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sign_swipe/app.dart';
import 'package:sign_swipe/ui/screens/progress_page.dart' show flame;
import 'package:sign_swipe/models/deck.dart';
import 'package:sign_swipe/models/sign_card.dart';
import 'package:sign_swipe/state/providers.dart';
import 'package:sign_swipe/ui/widgets/card_faces.dart';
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
  await tester.binding.setSurfaceSize(const Size(400, 1400));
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
    await tester.tap(find.byKey(const ValueKey('tab-study')));
    await tester.pumpAndSettle();
    expect(find.text('Food & Cafés'), findsOneWidget);
  });

  testWidgets('full session: flip, swipe left (got it), a right swipe goes back, results', (tester) async {
    await pumpApp(tester);
    expect(find.text('0 to review · 2 new'), findsOneWidget);

    await tester.tap(find.text('Start swiping'));
    await tester.pumpAndSettle();
    expect(find.text('0/2'), findsOneWidget);

    // A right swipe on the first card has nothing to go back to.
    await tester.drag(find.byKey(SwipeDeck.topCardKey), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(find.text('This is the first card.'), findsOneWidget);
    expect(find.text('0/2'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    // Flip the top card and check the back.
    await tester.tap(find.byTooltip('Flip card'));
    await tester.pumpAndSettle();
    final topIsGimbap = find.text('gimbap').evaluate().isNotEmpty;
    expect(find.byTooltip('Play pronunciation'), findsOneWidget);

    // Swipe the top card left (got it) by dragging.
    await tester.drag(find.byKey(SwipeDeck.topCardKey), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text('1/2'), findsOneWidget);

    // Halfway through a right pull the card being uncovered is the
    // previous one, not the next.
    final firstCard = topIsGimbap ? 'k1' : 'k2';
    final secondCard = topIsGimbap ? 'k2' : 'k1';
    String idOf(Element e) => (e.widget as CardFront).card.id;
    final pull = await tester.startGesture(tester.getCenter(find.byKey(SwipeDeck.topCardKey)));
    await pull.moveBy(const Offset(40, 0));
    await pull.moveBy(const Offset(60, 0));
    await tester.pump();
    expect(find.byType(CardFront).evaluate().map(idOf).toSet(), {firstCard, secondCard});
    expect(find.text('Replay'), findsNWidgets(2), reason: 'the stamp on the card, beside the button');
    await pull.cancel();
    await tester.pumpAndSettle();

    // A left pull stamps Know it.
    final push = await tester.startGesture(tester.getCenter(find.byKey(SwipeDeck.topCardKey)));
    await push.moveBy(const Offset(-40, 0));
    await push.moveBy(const Offset(-60, 0));
    await tester.pump();
    expect(find.text('Know it'), findsNWidgets(2));
    await push.cancel();
    await tester.pumpAndSettle();

    // A right swipe doesn't move on: the previous card comes back.
    await tester.drag(find.byKey(SwipeDeck.topCardKey), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(find.text('0/2'), findsOneWidget);
    await tester.tap(find.byTooltip('Flip card'));
    await tester.pumpAndSettle();
    expect(find.text('gimbap').evaluate().isNotEmpty, topIsGimbap);

    // Answer both with the button.
    await tester.tap(find.text('Know it'));
    await tester.pumpAndSettle();
    expect(find.text('1/2'), findsOneWidget);
    await tester.tap(find.text('Know it'));
    await tester.pumpAndSettle();

    expect(find.text('Session complete'), findsOneWidget);

    await tester.tap(find.text('Back to home'));
    await tester.pumpAndSettle();
    expect(find.text('2/20'), findsWidgets);
    // The streak flame is lit once today's study has started.
    final lit = tester.widget<Icon>(find.byIcon(Icons.local_fire_department_rounded).first);
    expect(lit.color, flame);
  });

  testWidgets('the home figures and recommended categories: real numbers, and each opens its page', (tester) async {
    await pumpApp(tester);
    expect(find.text("Today's goal"), findsOneWidget);
    expect(find.text('0/20'), findsOneWidget);
    expect(find.text('Lv 1'), findsWidgets);
    expect(find.text('Recommended categories'), findsOneWidget);

    // A category card opens that category.
    await tester.ensureVisible(find.byKey(const ValueKey('recommended-food')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('recommended-food')));
    await tester.pumpAndSettle();
    expect(find.text('Study this deck'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // See all goes to the study tab.
    await tester.ensureVisible(find.byKey(const ValueKey('categories-see-all')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('categories-see-all')));
    await tester.pumpAndSettle();
    expect(find.text('My sign collection'), findsOneWidget);

    // Signs collected opens the collected list.
    await tester.tap(find.byKey(const ValueKey('tab-home')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('stat-collected')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('stat-collected')));
    await tester.pumpAndSettle();
    expect(find.text('My collected signs'), findsOneWidget);
  });

  testWidgets('the settings cards change and save the real settings', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('tab-profile')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    final c = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));

    await tester.tap(find.descendant(of: find.byKey(const ValueKey('setting-session-size')), matching: find.text('30')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('setting-daily-new')));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byKey(const ValueKey('setting-daily-new')), matching: find.text('40')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('setting-roman-hint')));
    await tester.tap(find.byKey(const ValueKey('setting-roman-hint')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('setting-slow')));
    await tester.tap(find.byKey(const ValueKey('setting-slow')));
    await tester.pumpAndSettle();

    final s = c.read(settingsProvider);
    expect(s.sessionSize, 30);
    expect(s.dailyNewLimit, 40);
    expect(s.showRomanHint, isTrue);
    expect(s.speechRate, lessThan(1));
    // Saved, so they are there after a restart.
    final saved = (await SharedPreferences.getInstance()).getString('settings.v1')!;
    expect(saved, contains('"sessionSize":30'));
    expect(saved, contains('"dailyNewLimit":40'));
  });

  testWidgets('a short drag snaps back without answering', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Start swiping'));
    await tester.pumpAndSettle();

    await tester.timedDrag(find.byKey(SwipeDeck.topCardKey), const Offset(60, 0), const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(find.text('0/2'), findsOneWidget);
  });

  testWidgets('다시 보기 (button or right swipe) goes back to the card before, counting each card once; Know it moves on', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpApp(tester);
    await tester.tap(find.text('Start swiping'));
    await tester.pumpAndSettle();
    String top() => (tester.widget(find.byType(CardFront).last) as CardFront).card.id;
    expect(find.bySemanticsLabel('Replay: 0'), findsOneWidget);
    expect(find.bySemanticsLabel('Know it: 0'), findsOneWidget);

    // 5. On the first card there is nothing to go back to: a note, no change.
    final first = top();
    await tester.tap(find.text('Replay'));
    await tester.pumpAndSettle();
    expect(find.text('This is the first card.'), findsOneWidget);
    expect(find.text('0/2'), findsOneWidget);
    expect(top(), first);
    expect(find.bySemanticsLabel('Replay: 0'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    // 4. Know it moves on to the next card.
    await tester.tap(find.text('Know it'));
    await tester.pumpAndSettle();
    expect(find.text('1/2'), findsOneWidget);
    expect(find.bySemanticsLabel('Know it: 1'), findsOneWidget);
    final second = top();
    expect(second, isNot(first));

    // 1. The button goes back to the card just seen, its answer taken back.
    await tester.tap(find.text('Replay'));
    await tester.pumpAndSettle();
    expect(top(), first);
    expect(find.text('0/2'), findsOneWidget);
    expect(find.bySemanticsLabel('Replay: 1'), findsOneWidget);
    expect(find.bySemanticsLabel('Know it: 0'), findsOneWidget);

    // Forward again: the order holds.
    await tester.tap(find.text('Know it'));
    await tester.pumpAndSettle();
    expect(top(), second);

    // 2 and 3. A right swipe does the same, and the same card counts once.
    await tester.drag(find.byKey(SwipeDeck.topCardKey), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(top(), first);
    expect(find.text('0/2'), findsOneWidget);
    expect(find.bySemanticsLabel('Replay: 1'), findsOneWidget, reason: 'the same card again');

    // Z (take the last answer back) leaves the looked-again count alone.
    await tester.tap(find.text('Know it'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Replay: 1'), findsOneWidget);
    semantics.dispose();
  });
}
