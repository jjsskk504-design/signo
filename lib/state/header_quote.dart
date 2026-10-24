import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'providers.dart';

/// Lines that keep the learner going, shown under the name on home (l10n
/// keys; see strings.dart).
const studyQuotes = [
  'Today, too, a new sign will show you a new world.',
  'Know one more letter, and the world gets a little wider.',
  'Learning starts with a little curiosity.',
  "Today's step becomes tomorrow's skill.",
  'The moment you read something new, you start to understand it.',
  'Those who keep learning go further in the end.',
  "It's fine to get it wrong. That's how you learn.",
  'One thing learned today is confidence tomorrow.',
  'Look closely at the world and you see more to learn.',
  'Small finds grow into big knowledge.',
  'Every sign you read is a door that opens.',
  'A few minutes a day add up to a lot.',
  "Read slowly; there's no rush to understand.",
  'The street is your textbook today.',
  'What looked strange yesterday looks familiar today.',
];

/// Another quote than [last], at random (any one when there is no last).
int pickQuote(int count, int? last, Random random) {
  if (count <= 1) return 0;
  if (last == null || last < 0 || last >= count) return random.nextInt(count);
  // One of the others: skip over the last one.
  final i = random.nextInt(count - 1);
  return i >= last ? i + 1 : i;
}

/// The quote on the home header: a new one at each launch and each time the
/// learner comes back to home, never the one shown just before (kept on the
/// device across launches).
final headerQuoteProvider = NotifierProvider<HeaderQuoteNotifier, int>(HeaderQuoteNotifier.new);

class HeaderQuoteNotifier extends Notifier<int> {
  static const _key = 'headerQuote.last';

  /// Injectable for tests.
  static Random random = Random();

  @override
  int build() => _pick();

  /// A different quote, as when home is opened again.
  void next() => state = _pick();

  int _pick() {
    final prefs = ref.read(sharedPreferencesProvider);
    final i = pickQuote(studyQuotes.length, prefs.getInt(_key), random);
    prefs.setInt(_key, i);
    return i;
  }
}
