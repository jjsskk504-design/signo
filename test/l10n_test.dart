import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/l10n/strings.dart';
import 'package:sign_swipe/models/settings.dart';

/// Every string the UI asks for exists in every app language, with the
/// same {placeholders}; nothing is left untranslated by accident.
void main() {
  // t('...'), t("..."), tn(n, '...', '...'), and keys kept in lists for later
  // translation (onboarding steps, capture guidance) marked by the call sites.
  final calls = RegExp(r"""\.tn?\(\s*(?:[^,'"()]+,\s*)?((?:'(?:[^'\\]|\\.)*'|"(?:[^"\\]|\\.)*")(?:\s*,\s*(?:'(?:[^'\\]|\\.)*'|"(?:[^"\\]|\\.)*"))*)""");
  final literal = RegExp(r"'((?:[^'\\]|\\.)*)'" '|' r'"((?:[^"\\]|\\.)*)"');

  String unescape(String s) => s.replaceAll(r"\'", "'").replaceAll(r'\n', '\n').replaceAll(r'\"', '"');

  Set<String> keysInCode() {
    final keys = <String>{};
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart') || f.path.contains('l10n')) continue;
      final src = f.readAsStringSync();
      for (final m in calls.allMatches(src)) {
        for (final l in literal.allMatches(m.group(1)!)) {
          keys.add(unescape(l.group(1) ?? l.group(2)!));
        }
      }
    }
    return keys;
  }

  Set<String> placeholders(String s) => RegExp(r'\{(\w+)\}').allMatches(s).map((m) => m.group(1)!).toSet();

  test('every UI string used in the code is translated', () {
    final missing = keysInCode().where((k) => !strings.containsKey(k)).toList()..sort();
    expect(missing, isEmpty, reason: 'add these to lib/l10n/strings.dart');
  });

  test('keys translated where they are defined: onboarding and camera guidance', () {
    final src = File('lib/ui/screens/onboarding_screen.dart').readAsStringSync() +
        File('lib/scan/quality/capture_quality.dart').readAsStringSync();
    final defined = RegExp(r"""(?:title|body|=>)\s*:?\s*('(?:[^'\\]|\\.)*'|"(?:[^"\\]|\\.)*")""")
        .allMatches(src)
        .map((m) => unescape(m.group(1)!.substring(1, m.group(1)!.length - 1)))
        .where((s) => RegExp('[A-Za-z]{3}').hasMatch(s));
    final missing = defined.where((k) => !strings.containsKey(k)).toList();
    expect(missing, isEmpty);
  });

  test('every entry has all four languages with the same placeholders', () {
    for (final e in strings.entries) {
      expect(e.value, hasLength(4), reason: e.key);
      for (final t in e.value) {
        expect(t.trim(), isNotEmpty, reason: e.key);
        expect(placeholders(t), placeholders(e.key), reason: '${e.key} → $t');
      }
    }
  });

  test('tr fills placeholders and falls back to English', () {
    expect(tr('ko', '{n} signs', {'n': 3}), '간판 3개');
    expect(tr('zh-Hans', 'Search signs'), '搜索招牌');
    expect(tr('en', '{n} signs', {'n': 3}), '3 signs');
    expect(tr('ja', 'Not a key'), 'Not a key');
    expect(languageNameIn('vi', 'ja'), 'Tiếng Nhật');
    expect(languageNameIn('en', 'xx'), 'XX');
  });

  test('first run picks the phone language when the app has it', () {
    expect(AppSettings.matchLanguage('ja-JP'), 'ja');
    expect(AppSettings.matchLanguage('zh-Hant-TW'), 'zh-Hans');
    expect(AppSettings.matchLanguage('vi'), 'vi');
    expect(AppSettings.matchLanguage('fr-FR'), 'en');
    expect(AppSettings.matchLanguage(null), 'en');
    expect(appLanguages.toSet(), AppSettings.uiLanguages.keys.toSet());
  });
}
