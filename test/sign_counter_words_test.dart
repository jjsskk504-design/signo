import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/l10n/strings.dart';

/// Signs are counted one way in each language (QA L-7): 看板 with 枚 in
/// Japanese (not 個 in some places), 招牌 with 个 in Chinese (块 read alone
/// can mean money).
void main() {
  test('Japanese counts signs in 枚', () {
    final mixed = [for (final v in strings.values) if (v[0].contains('看板') && v[0].contains('個') && !v[0].contains('個人')) v[0]];
    expect(mixed, isEmpty);
  });

  test('Chinese counts signs in 个', () {
    expect([for (final v in strings.values) if (v[1].contains('块')) v[1]], isEmpty);
  });
}
