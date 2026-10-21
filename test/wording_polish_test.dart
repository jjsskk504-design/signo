import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/l10n/strings.dart';

/// Small wording fixes from the QA report.
void main() {
  test('Korean: a known sign is "외움", not the stiff "앎" (QA L-9)', () {
    expect(tr('ko', 'Known'), '외움');
    expect(tr('ko', '{known} known · {mastered} mastered · {fresh} new', {'known': 2, 'mastered': 0, 'fresh': 18}), '외운 간판 2 · 완전히 익힘 0 · 새 카드 18');
  });

  test('Japanese: settings and profile descriptions are polite like the rest of the settings (QA L-11)', () {
    for (final en in [
      'See how your study is going so far.',
      'Share signs with other learners.',
      'Manage how the app works.',
      'Set up how you use the app.',
      'How many cards to study in one go.',
      'How many new signs to learn each day.',
    ]) {
      expect(tr('ja', en), isNot(matches(RegExp(r'(よう|ぼう)。$'))), reason: en);
      expect(tr('ja', en), endsWith('ます。'), reason: en);
    }
  });
}
