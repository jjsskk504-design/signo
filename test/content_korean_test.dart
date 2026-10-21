import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// With the app in Korean, what a sign means is explained in Korean too,
/// not shown in English (QA M-4): every card's meaning, every word of its
/// breakdown, every tip and every everyday sign word has a Korean entry.
void main() {
  final decks = (jsonDecode(File('assets/content/decks.json').readAsStringSync()) as Map)['decks'] as List;
  final cards = [for (final d in decks) ...(d['cards'] as List).cast<Map<String, dynamic>>()];

  List<String> missing(Iterable<(String, Map?)> entries) => [for (final (what, map) in entries) if (map != null && (map['ko'] as String? ?? '').isEmpty) what];

  test('card meanings', () {
    expect(missing([for (final c in cards) (c['id'] as String, c['meaning'] as Map)]), isEmpty);
  });

  test('word breakdowns', () {
    expect(
      missing([
        for (final c in cards)
          for (final m in (c['breakdown'] as List? ?? const []).cast<Map>()) ('${c['id']} ${m['ko']}', m['gloss'] as Map),
      ]),
      isEmpty,
    );
  });

  test('tips', () {
    expect(missing([for (final c in cards) (c['id'] as String, c['tip'] as Map?)]), isEmpty);
  });

  test('everyday sign words', () {
    final words = (jsonDecode(File('assets/content/words.json').readAsStringSync()) as Map)['words'] as Map;
    expect(missing([for (final e in words.entries) (e.key as String, e.value as Map)]), isEmpty);
  });

  test('a Korean meaning is Korean, not a copy of the English', () {
    final copied = [
      for (final c in cards)
        if ((c['meaning'] as Map)['ko'] case final String ko when ko == (c['meaning'] as Map)['en'] || !RegExp('[가-힣]').hasMatch(ko)) c['id'],
    ];
    expect(copied, isEmpty);
  });
}
