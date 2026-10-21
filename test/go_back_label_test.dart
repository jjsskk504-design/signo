import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/l10n/strings.dart';

import 'support/pump_app.dart';

/// The button that brings back the card before reads as going back, not
/// as playing something again (QA M-3: "Replay", "もう一度", "再看一次").
void main() {
  test('each language names it as going back to the card before', () {
    expect(tr('ja', 'Go back'), '前のカード');
    expect(tr('zh-Hans', 'Go back'), '上一张');
    expect(tr('vi', 'Go back'), 'Thẻ trước');
    expect(tr('ko', 'Go back'), '다시 보기', reason: 'the name the Korean screens already use');
    expect(tr('ja', 'Go back: {n}', {'n': 2}), '前のカード: 2');
  });

  testWidgets('the study screen shows it', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Start swiping'));
    await tester.pumpAndSettle();
    expect(find.text('Go back'), findsOneWidget);
    expect(find.text('Replay'), findsNothing);
    expect(find.bySemanticsLabel('Go back: 0'), findsOneWidget);
  });
}
