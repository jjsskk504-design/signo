import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sign_swipe/app.dart';
import 'package:sign_swipe/models/deck.dart';
import 'package:sign_swipe/state/providers.dart';

import '../fakes/sample_decks.dart';

/// Starts the real app the way every widget test should: stored values in
/// a fresh in-memory store, the small [decks] catalog instead of the bundled
/// content, ports swapped through [overrides], a fixed surface, and settled.
/// [onboarded] skips the first-run screens.
Future<void> pumpApp(
  WidgetTester tester, {
  bool onboarded = true,
  Map<String, Object> prefs = const {},
  List<Deck>? decks,
  List<Override> overrides = const [],
  Size size = const Size(400, 1400),
}) async {
  SharedPreferences.setMockInitialValues({
    if (onboarded) 'settings.v1': '{"onboarded":true,"haptics":false}',
    ...prefs,
  });
  final store = await SharedPreferences.getInstance();
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(store),
      decksProvider.overrideWith((ref) async => decks ?? sampleDecks),
      ...overrides,
    ],
    child: const SignSwipeApp(),
  ));
  await tester.pumpAndSettle();
}
