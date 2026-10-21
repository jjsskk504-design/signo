import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sign_swipe/app.dart';
import 'package:sign_swipe/ui/screens/brand_splash.dart';
import 'package:sign_swipe/models/deck.dart';
import 'package:sign_swipe/models/sign_card.dart';
import 'package:sign_swipe/state/providers.dart';
import 'package:sign_swipe/ui/screens/card_detail_page.dart';
import 'package:sign_swipe/ui/screens/collected_page.dart';
import 'package:sign_swipe/ui/widgets/sign_collection.dart';

final _decks = [
  const Deck(id: 'food', title: {'en': 'Food & Cafés'}, category: 'food', level: 1, icon: '🍜', cards: [
    SignCard(id: 'k1', deckId: 'food', textKo: '김밥', romanization: 'gimbap', meaning: {'en': 'Seaweed rice roll'}),
    SignCard(id: 'k2', deckId: 'food', textKo: '커피', romanization: 'keopi', meaning: {'en': 'Coffee'}),
  ]),
  const Deck(id: 'transit', title: {'en': 'Getting Around'}, category: 'transit', level: 1, icon: '🚇', cards: [
    SignCard(id: 't1', deckId: 'transit', textKo: '출구', romanization: 'chulgu', meaning: {'en': 'Exit'}),
    SignCard(id: 't2', deckId: 'transit', textKo: '입구', romanization: 'ipgu', meaning: {'en': 'Entrance'}),
    SignCard(id: 't3', deckId: 'transit', textKo: '지하철', romanization: 'jihacheol', meaning: {'en': 'Subway'}),
  ]),
];

Future<ProviderContainer> pumpHome(WidgetTester tester, {List<String> studied = const []}) async {
  SharedPreferences.setMockInitialValues({'settings.v1': '{"onboarded":true,"haptics":false}'});
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(overrides: [
    sharedPreferencesProvider.overrideWithValue(prefs),
    decksProvider.overrideWith((ref) async => _decks),
    brandSplashEnabledProvider.overrideWithValue(false),
  ]);
  addTearDown(container.dispose);
  await tester.binding.setSurfaceSize(const Size(420, 1600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const SignSwipeApp()));
  await tester.pumpAndSettle();
  // The collection is on the study tab.
  await tester.tap(find.byKey(const ValueKey('tab-study')));
  await tester.pumpAndSettle();
  for (final id in studied) {
    container.read(progressProvider.notifier).studyWord(id);
  }
  await tester.pumpAndSettle();
  return container;
}

/// A sign's Korean in the list (its drawn signboard shows it too).
Finder listed(String ko) => find.descendant(of: find.byType(ListView), matching: find.text(ko));

Future<void> tapVisible(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the collected count and the list come from the same study data', (tester) async {
    final c = await pumpHome(tester, studied: ['k1', 't1', 't2']);
    expect(c.read(collectionProvider).collected, 3);
    expect(c.read(collectedSignsProvider).map((s) => s.card.id).toSet(), {'k1', 't1', 't2'});

    await tapVisible(tester, find.byKey(const ValueKey('collected-open')));
    expect(find.byType(CollectedPage), findsOneWidget);
    expect(find.text('Total 3'), findsOneWidget);
    for (final ko in ['김밥', '출구', '입구']) {
      expect(listed(ko), findsWidgets);
    }
    expect(listed('커피'), findsNothing, reason: 'never studied');

    // Search by meaning, then by Korean.
    await tester.enterText(find.byKey(const ValueKey('collected-search')), 'exit');
    await tester.pumpAndSettle();
    expect(listed('출구'), findsWidgets);
    expect(listed('김밥'), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('collected-search')), '입');
    await tester.pumpAndSettle();
    expect(listed('입구'), findsWidgets);
    expect(listed('출구'), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('collected-search')), '');
    await tester.pumpAndSettle();

    // Category filter.
    await tapVisible(tester, find.text('Getting Around · 2'));
    expect(listed('김밥'), findsNothing);
    expect(listed('출구'), findsWidgets);

    // A sign opens its details.
    await tester.tap(listed('출구').first);
    await tester.pumpAndSettle();
    expect(find.byType(CardDetailPage), findsOneWidget);
    expect(find.text('Exit'), findsWidgets);
  });

  testWidgets('the categories sheet shows each category and opens it filtered', (tester) async {
    await pumpHome(tester, studied: ['k1', 't1', 't2']);
    await tapVisible(tester, find.byKey(const ValueKey('categories-open')));
    expect(find.text('Collection by category'), findsOneWidget);
    expect(find.text('2 of 2 categories'), findsOneWidget);
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('67%')), findsOneWidget, reason: 'transit: 2 of 3');

    await tester.tap(find.byKey(const ValueKey('category-transit')));
    await tester.pumpAndSettle();
    expect(find.byType(CollectedPage), findsOneWidget);
    expect(listed('출구'), findsWidgets);
    expect(listed('입구'), findsWidgets);
    expect(listed('김밥'), findsNothing);
  });

  testWidgets('with nothing collected the list says so and offers to add a sign', (tester) async {
    await pumpHome(tester);
    await tapVisible(tester, find.byKey(const ValueKey('collected-open')));
    expect(find.text('No signs collected yet.'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Add a sign'), findsOneWidget);
  });
}
