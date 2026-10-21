import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/models/deck.dart';
import 'package:sign_swipe/models/sign_card.dart';
import 'package:sign_swipe/ui/screens/card_detail_page.dart';

import 'support/pump_app.dart';

/// A screen reader names a sign's picture in the app's language (QA L-8:
/// it said "Korean sign photo" in every language).
void main() {
  final deck = Deck(
    id: 'food',
    title: const {'en': 'Food'},
    category: 'food',
    level: 1,
    icon: '🍜',
    cards: const [SignCard(id: 'f1', deckId: 'food', textKo: '식당', romanization: 'sikdang', meaning: {'en': 'Restaurant'}, imageAsset: 'assets/photos/gimbap7.jpg')],
  );

  for (final (lang, label) in [('ko', '한국 간판 사진'), ('ja', '韓国の看板写真'), ('zh-Hans', '韩国招牌照片'), ('vi', 'Ảnh biển hiệu Hàn Quốc')]) {
    testWidgets('$lang: "$label"', (tester) async {
      await pumpApp(tester, decks: [deck], prefs: {'settings.v1': '{"onboarded":true,"haptics":false,"uiLanguage":"$lang"}'});
      tester.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute<void>(builder: (_) => const CardDetailPage(cardId: 'f1')));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(label), findsWidgets);
      expect(find.bySemanticsLabel('Korean sign photo'), findsNothing);
    });
  }
}
