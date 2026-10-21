import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/l10n/strings.dart';

/// Japanese and Chinese text uses full-width punctuation (！？（）：；，),
/// as people there write it, not the half-width marks of English (QA L-6).
void main() {
  // Half-width marks, except between digits (1,000 · 10:00 · 192.168.0.10:8080).
  final halfWidth = RegExp(r'[!?(),;:]');
  bool bad(String s) => halfWidth.hasMatch(s.replaceAll(RegExp(r'(?<=[0-9])[,:](?=[0-9])'), ''));

  test('app texts', () {
    final found = [
      for (final e in strings.entries)
        for (final i in [0, 1])
          if (bad(e.value[i])) '${['ja', 'zh'][i]}: ${e.value[i]}',
    ];
    expect(found, isEmpty);
  });

  test('sign content', () {
    final found = <String>[];
    void walk(Object? o) {
      if (o is Map) {
        for (final lang in ['ja', 'zh']) {
          if (o[lang] case final String s when bad(s)) found.add('$lang: $s');
        }
        o.values.forEach(walk);
      } else if (o is List) {
        o.forEach(walk);
      }
    }

    for (final f in ['decks', 'words', 'photos']) {
      walk(jsonDecode(File('assets/content/$f.json').readAsStringSync()));
    }
    expect(found, isEmpty);
  });
}
