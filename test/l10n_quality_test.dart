import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/l10n/strings.dart';

/// Every translation is whole, in its own language and script, and free of
/// broken characters: no Japanese kana in Chinese, no Korean left in
/// Japanese, Chinese or Vietnamese (unless the English has it too, as a
/// quoted sign word), no English left where a translation should be, and no
/// replacement characters or mojibake from a wrong encoding.
void main() {
  final hangul = RegExp(r'[가-힣]'), kana = RegExp(r'[぀-ヿ]'), han = RegExp(r'[一-鿿]');
  final latinWord = RegExp(r'[A-Za-z]{4,}');
  // U+FFFD, control characters, and UTF-8 read as Latin-1 (Ã©, â€, ê°…).
  final broken = RegExp('[�\u0000-\u0008\u000B\u000C\u000E-\u001F]|Ã[\u0080-¿]|â€|[ê-í][\u0080-¿]');
  const langs = ['ja', 'zh', 'vi', 'ko'];

  List<String> issues() {
    final out = <String>[];
    strings.forEach((en, list) {
      if (list.length != 4) out.add('${list.length} translations: $en');
      if (broken.hasMatch(en)) out.add('broken key: $en');
      final keyHangul = hangul.hasMatch(en), keyHan = han.hasMatch(en), keyKana = kana.hasMatch(en);
      for (var i = 0; i < list.length && i < 4; i++) {
        // Placeholders ({n}, {from}) are filled in later, in any language.
        final s = list[i].replaceAll(RegExp(r'\{\w+\}'), ''), l = langs[i];
        if (list[i].trim().isEmpty) out.add('empty $l: $en');
        if (broken.hasMatch(s)) out.add('broken $l: $s');
        switch (l) {
          case 'ja':
            if (hangul.hasMatch(s) && !keyHangul) out.add('Korean in ja: $s');
            if (!kana.hasMatch(s) && !han.hasMatch(s) && latinWord.hasMatch(s)) out.add('ja not translated: $en => $s');
          case 'zh':
            if (kana.hasMatch(s) && !keyKana) out.add('Japanese kana in zh: $s');
            if (hangul.hasMatch(s) && !keyHangul) out.add('Korean in zh: $s');
            if (!han.hasMatch(s) && latinWord.hasMatch(s)) out.add('zh not translated: $en => $s');
          case 'vi':
            if ((kana.hasMatch(s) && !keyKana) || (han.hasMatch(s) && !keyHan)) out.add('CJK in vi: $s');
            if (hangul.hasMatch(s) && !keyHangul) out.add('Korean in vi: $s');
          case 'ko':
            if (!hangul.hasMatch(s) && latinWord.hasMatch(s)) out.add('ko not translated: $en => $s');
            if (kana.hasMatch(s) && !keyKana) out.add('Japanese kana in ko: $s');
        }
        if (list[i] == en && latinWord.hasMatch(s) && l != 'vi') out.add('same as English in $l: $en');
      }
    });
    return out;
  }

  test('every translation is whole, in its own language, with no broken characters', () {
    final found = issues();
    expect(found, isEmpty, reason: found.join('\n'));
  });

  test('content (cards, words, photos): every text in every app language, no broken characters', () {
    const content = ['en', 'ja', 'zh', 'vi', 'ko'];
    final problems = <String>[];
    // A map of language → text, anywhere in the content files.
    void walk(Object? o, String path) {
      if (o is Map) {
        final keys = o.keys.cast<String>();
        if (keys.contains('en') && keys.every((k) => RegExp(r'^[a-z]{2}$').hasMatch(k))) {
          final isAreaTr = path.endsWith('.tr');
          for (final l in content) {
            // A sign line needs no translation into its own language (the
            // caller checks those below).
            if (!isAreaTr && !o.containsKey(l)) problems.add('$path: no $l');
          }
          for (final MapEntry(:key, :value) in o.entries) {
            if (value is String && (value.trim().isEmpty || broken.hasMatch(value))) problems.add('$path.$key: "$value"');
          }
          return;
        }
        o.forEach((k, v) => walk(v, '$path.$k'));
      } else if (o is List) {
        for (var i = 0; i < o.length; i++) {
          walk(o[i], '$path[$i]');
        }
      }
    }

    for (final f in Directory('assets/content').listSync().whereType<File>().where((f) => f.path.endsWith('.json'))) {
      final json = jsonDecode(f.readAsStringSync());
      walk(json, f.uri.pathSegments.last);
      if (!f.path.endsWith('photos.json')) continue;
      (json['photos'] as Map).forEach((key, photo) {
        for (final area in (photo as Map)['areas'] as List) {
          final a = area as Map;
          if (a['text'] == null || a['lang'] == null) continue;
          final tr = (a['tr'] as Map?) ?? const {};
          for (final l in content) {
            if (l != a['lang'] && tr[l] == null) problems.add('$key "${a['text']}" (${a['lang']}): no $l');
          }
        }
      });
    }
    expect(problems, isEmpty, reason: problems.join('\n'));
  });

  test('a string with no translation falls back to English, never to another language', () {
    expect(tr('ja', 'No such key, only English'), 'No such key, only English');
    expect(tr('zh-Hans', 'No such key, only English'), 'No such key, only English');
    for (final (i, lang) in [(0, 'ja'), (1, 'zh-Hans'), (2, 'vi'), (3, 'ko')]) {
      expect(tr(lang, 'Settings'), strings['Settings']![i], reason: lang);
    }
    expect(tr('en', 'Settings'), 'Settings');
  });
}
