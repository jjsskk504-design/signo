import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/data/content_repository.dart';
import 'package:sign_swipe/l10n/strings.dart';
import 'package:sign_swipe/state/providers.dart';
import 'package:sign_swipe/ui/screens/card_detail_page.dart';
import 'package:sign_swipe/ui/screens/card_photo_page.dart';
import 'package:sign_swipe/ui/screens/community/login_page.dart';
import 'package:sign_swipe/ui/screens/community/new_post_page.dart';
import 'package:sign_swipe/ui/screens/progress_page.dart';

import 'support/pump_app.dart';

/// Every screen a learner goes through, in every app language, on a small
/// phone (375 x 812) with the bundled content: no English UI string shown
/// untranslated, no stray English words in Japanese, Chinese or Korean, and
/// nothing cut off or overlapping (an overflow fails the test by itself).
void main() {
  final decks = ContentRepository.parseDecks(File(ContentRepository.assetPath).readAsStringSync());
  final photos = ContentRepository.parsePhotos(File(ContentRepository.photosPath).readAsStringSync());
  final card = decks.expand((d) => d.cards).firstWhere((c) => c.id == 'svc-ucheguk');

  // Words that stay as they are in every language: the app's name and
  // units, and sign text that is English on the sign itself.
  final allowed = RegExp(r'^(Signo|XP|Lv|KOREA|POST|Korea|Post)$');
  // How the Korean is said (ucheguk, uche): shown in every language.
  final romanized = <String>{
    for (final c in decks.expand((d) => d.cards)) ...[
      ...RegExp(r'[A-Za-z]+').allMatches(c.romanization).map((m) => m.group(0)!.toLowerCase()),
      for (final m in c.breakdown) m.roman.toLowerCase(),
    ],
  };
  final latinWord = RegExp(r'[A-Za-z]{4,}');

  List<String> shown(WidgetTester tester) => [
        for (final w in tester.widgetList<Text>(find.byType(Text)))
          if ((w.data ?? w.textSpan?.toPlainText()) case final s?) s,
        for (final w in tester.widgetList<RichText>(find.byType(RichText))) w.text.toPlainText(),
      ];

  for (final lang in appLanguages) {
    testWidgets('$lang: every screen is in $lang, whole and uncut on a small phone', (tester) async {
      await pumpApp(
        tester,
        size: const Size(375, 812),
        decks: decks,
        prefs: {'settings.v1': '{"onboarded":true,"haptics":false,"uiLanguage":"$lang"}'},
        overrides: [photosProvider.overrideWith((ref) async => photos)],
      );
      final seen = <String, Set<String>>{};
      void look(String where) => seen.putIfAbsent(where, () => {}).addAll(shown(tester));
      Future<void> open(String where, Widget page, [Future<void> Function()? also]) async {
        tester.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute<void>(builder: (_) => page));
        await tester.pumpAndSettle();
        look(where);
        if (also != null) {
          await also();
          look(where);
        }
        tester.state<NavigatorState>(find.byType(Navigator).first).pop();
        await tester.pumpAndSettle();
      }

      look('home');
      for (final tab in ['tab-study', 'tab-wordbook', 'tab-community', 'tab-profile']) {
        if (find.byKey(ValueKey(tab)).evaluate().isEmpty) continue;
        await tester.tap(find.byKey(ValueKey(tab)).first);
        await tester.pumpAndSettle();
        look(tab);
      }
      // Settings, from the profile tab.
      final settings = find.byKey(const ValueKey('profile-settings'));
      await tester.scrollUntilVisible(settings, 200, scrollable: find.byType(Scrollable).last);
      await tester.pumpAndSettle();
      look('tab-profile');
      await tester.tap(settings);
      await tester.pumpAndSettle();
      look('settings');
      // The settings sheet: close it.
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-home')).first);
      await tester.pumpAndSettle();

      // Today's study: the plan sheet, then the first card.
      await tester.tap(find.byKey(const ValueKey('today-start')));
      await tester.pumpAndSettle();
      look('plan');
      final start = find.byKey(const ValueKey('plan-start'));
      await tester.ensureVisible(start);
      await tester.pumpAndSettle();
      await tester.tap(start);
      await tester.pumpAndSettle();
      look('session');
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pumpAndSettle();

      await open('progress', const ProgressPage());
      await open('card', CardDetailPage(cardId: card.id));
      await open('photo analysis', CardPhotoPage(card: card, photo: photos[card.photo]!, hideAnswer: false));
      await open('sign in', const LoginPage(), () async {
        // The second segment: create an account.
        await tester.tap(find.descendant(of: find.byType(SegmentedButton<bool>), matching: find.byType(Text)).at(1));
        await tester.pumpAndSettle();
      });
      await open('new post', const NewPostPage());

      final problems = <String>{};
      seen.forEach((where, texts) {
        for (final s in texts) {
          if (lang != 'en' && strings.containsKey(s) && tr(lang, s) != s) problems.add('$where, untranslated: $s');
          if (lang == 'en' || lang == 'vi') continue;
          for (final w in latinWord.allMatches(s).map((m) => m.group(0)!)) {
            if (!allowed.hasMatch(w) && !romanized.contains(w.toLowerCase())) problems.add('$where, English in $lang: $s');
          }
        }
      });
      expect(problems, isEmpty, reason: problems.join('\n'));
    });
  }
}
