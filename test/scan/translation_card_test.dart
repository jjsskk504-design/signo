import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/scan/translation_card.dart';

Future<void> pumpCard(WidgetTester tester, {required String text, String? from, String to = 'en'}) =>
    tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        home: Scaffold(body: TranslationCard(text: text, from: from, to: to, onLanguage: (_) {})),
      ),
    ));

void main() {
  testWidgets('Korean sign for a Korean-language user needs no translation', (tester) async {
    await pumpCard(tester, text: '약국', from: 'ko', to: 'ko');
    await tester.pump();
    expect(find.text('Already in your language'), findsOneWidget);
    expect(find.text('yakguk'), findsOneWidget); // Korean keeps its romanization
  });

  testWidgets('phone numbers are not translated', (tester) async {
    await pumpCard(tester, text: '541-1959');
    await tester.pump();
    expect(find.text('Numbers only, nothing to translate'), findsOneWidget);
    expect(find.byType(PopupMenuButton<String>), findsNothing);
  });

  testWidgets('an unknown language asks the user to choose it', (tester) async {
    await pumpCard(tester, text: 'Sawasdee');
    await tester.pump();
    expect(find.text('Choose the language'), findsOneWidget);
    expect(find.textContaining("couldn't tell the language"), findsOneWidget);
  });
}
