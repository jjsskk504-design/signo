// Renders the real app at phone size to PNG files for design review:
//   flutter test test/screenshots --update-goldens --dart-define=SCREENSHOTS=true
// Output: test/screenshots/shots/*.png (not compared in normal runs).
// Uses Roboto and Material Icons from the Flutter SDK, and Malgun Gothic and
// Segoe UI Emoji from Windows for Korean text and emoji.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sign_swipe/app.dart';
import 'package:sign_swipe/ui/screens/brand_splash.dart';
import 'package:sign_swipe/scan/photo_explorer.dart';
import 'package:sign_swipe/state/providers.dart';
import 'package:sign_swipe/data/progress_repository.dart' show dayKey;
import 'package:sign_swipe/models/word_entry.dart';
import 'package:sign_swipe/scan/quality/photo_quality.dart';
import 'package:sign_swipe/state/wordbook.dart';
import 'package:sign_swipe/ui/screens/card_photo_page.dart';
import 'package:sign_swipe/ui/screens/community/login_page.dart';
import 'package:sign_swipe/ui/screens/progress_page.dart';
import 'package:sign_swipe/ui/screens/wordbook_page.dart';
import 'package:sign_swipe/ui/screens/wordbook_review_page.dart';
import 'package:sign_swipe/ui/widgets/photo_quality_sheet.dart';
import 'package:sign_swipe/ui/widgets/sign_tile.dart';
import 'package:sign_swipe/ui/widgets/word_widgets.dart';

const enabled = bool.fromEnvironment('SCREENSHOTS');
const phone = Size(390, 844);

Future<void> loadFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'] ?? '${Platform.environment['USERPROFILE']}/flutter';
  final mf = '$root/bin/cache/artifacts/material_fonts';
  Future<void> family(String name, List<String> files) async {
    final loader = FontLoader(name);
    for (final f in files) {
      if (File(f).existsSync()) loader.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
    }
    await loader.load();
  }

  await family('Roboto', [for (final w in ['regular', 'medium', 'bold', 'black']) '$mf/roboto-$w.ttf']);
  await family('MaterialIcons', ['$mf/materialicons-regular.otf']);
  await family('Malgun Gothic', ['C:/Windows/Fonts/malgun.ttf', 'C:/Windows/Fonts/malgunbd.ttf']);
  await family('Segoe UI Emoji', ['C:/Windows/Fonts/seguiemj.ttf']);
  await family('Yu Gothic', ['C:/Windows/Fonts/YuGothR.ttc', 'C:/Windows/Fonts/YuGothB.ttc']);
  await family('Microsoft YaHei', ['C:/Windows/Fonts/msyh.ttc', 'C:/Windows/Fonts/msyhbd.ttc']);
}

/// Decodes every image on screen (image codecs need real async).
Future<void> settleImages(WidgetTester tester) async {
  for (var pass = 0; pass < 2; pass++) {
    await tester.runAsync(() async {
      for (final e in find.byType(Image).evaluate().toList()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    await tester.pumpAndSettle();
  }
}

Future<void> shot(WidgetTester tester, String name) async {
  await settleImages(tester);
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/$name.png'));
}

Future<void> pumpRealApp(WidgetTester tester, {bool dark = false, String lang = 'en'}) async {
  final today = DateTime.now();
  final days = [for (var i = 6; i >= 1; i--) dayKey(DateTime(today.year, today.month, today.day - i))];
  const counts = [12, 20, 9, 20, 16, 20];
  final words = {for (var d = 0; d < 6; d++) days[d]: [for (var i = 0; i < counts[d]; i++) 'example-${days[d]}-$i']};
  final log = {
    'words': words,
    'xp': {for (var d = 0; d < 6; d++) days[d]: counts[d] * 10 + (counts[d] >= 20 ? 50 : 0)},
    'badges': {'first-word': days[0], 'first-mission': days[1], 'streak-3': days[2], 'words-50': days[4]},
    'ever': [for (final l in words.values) ...l],
  };
  SharedPreferences.setMockInitialValues({
    'settings.v1': '{"onboarded":true,"haptics":false,"swipeSound":false,"uiLanguage":"$lang"}',
    'studyDays.v1': days,
    'studyLog.v1': jsonEncode(log),
  });
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = phone * 2;
  tester.view.devicePixelRatio = 2;
  tester.platformDispatcher.platformBrightnessTestValue = dark ? Brightness.dark : Brightness.light;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  await tester.pumpWidget(ProviderScope(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs), brandSplashEnabledProvider.overrideWithValue(false)],
    child: const SignSwipeApp(),
  ));
  // Content loads from the bundled JSON; wait for the spinner to go.
  for (var i = 0; i < 50 && find.byType(CircularProgressIndicator).evaluate().isNotEmpty; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    if (enabled) await loadFonts();
  });

  // One test: tests run in one process and later pumps of a fresh app
  // never settle, so every screen is taken from the same app.
  testWidgets('app screens', (tester) async {
    await pumpRealApp(tester);
    await shot(tester, '01_home');

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    await shot(tester, '02_home_dark');
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Search signs'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'exit');
    await tester.pumpAndSettle();
    await shot(tester, '07_search');
    await tester.pageBack();
    await tester.pumpAndSettle();

    Future<void> tab(String name) async {
      await tester.tap(find.byKey(ValueKey('tab-$name')));
      await tester.pumpAndSettle();
    }

    await tab('study');
    await tester.scrollUntilVisible(find.text('Getting Around'), 200);
    await tester.ensureVisible(find.text('Getting Around'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Getting Around'));
    await tester.pumpAndSettle();
    await shot(tester, '08_deck');
    await tester.tap(find.text('Exit').first);
    await tester.pumpAndSettle();
    await shot(tester, '09_detail');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    // The last categories show after "See all".
    final seeAll = find.byKey(const ValueKey('collection-all'));
    await tester.scrollUntilVisible(seeAll, 200);
    await tester.ensureVisible(seeAll);
    await tester.pumpAndSettle();
    await tester.tap(seeAll);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Health & Medical'), 200);
    await tester.ensureVisible(find.text('Health & Medical'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Health & Medical'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Study this deck'));
    await tester.pumpAndSettle();
    await shot(tester, '03_card_front');

    await tester.tap(find.byTooltip('Flip card'));
    await tester.pumpAndSettle();
    await shot(tester, '04_card_back');

    await tester.tap(find.byTooltip('Flip card'));
    await tester.pumpAndSettle();
    // The cards under the top one have the button too; tap the reachable one.
    await tester.tap(find.byKey(const ValueKey('explore-photo')).hitTestable());
    await tester.pumpAndSettle();
    await shot(tester, '05_photo_analysis');

    await tester.tapAt(tester.getCenter(find.byKey(const ValueKey('area-6'))));
    await tester.pumpAndSettle();
    await shot(tester, '06_photo_area');
    // The first card of a session varies; look for an area with a word breakdown.
    await tester.tap(find.byTooltip('Back to the whole photo'));
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.byKey(const ValueKey('area-0'))));
    await tester.pumpAndSettle();
    for (var i = 1; i < 12 && find.text('Word by word').evaluate().isEmpty; i++) {
      final area = find.byKey(ValueKey('area-$i'));
      if (area.evaluate().isEmpty) break;
      await tester.tap(find.byTooltip('Back to the whole photo'));
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getCenter(area));
      await tester.pumpAndSettle();
    }
    await shot(tester, '06b_photo_words');

    // Every line of a dense notice can be read: a table row, then 품절.
    final explorer = tester.element(find.byType(PhotoExplorer));
    final scope = ProviderScope.containerOf(explorer);
    final yak = scope.read(photoProvider('yak9'))!;
    final yakCard = scope.read(allCardsProvider).firstWhere((c) => c.photo == 'yak9');
    Navigator.of(explorer).push(MaterialPageRoute<void>(builder: (_) => CardPhotoPage(card: yakCard, photo: yak, hideAnswer: false)));
    await tester.pumpAndSettle();
    Future<void> tapLine(String text) async {
      final i = yak.areas.indexWhere((a) => a.text == text);
      await tester.tapAt(tester.getCenter(find.byKey(ValueKey('area-$i')).last));
      await tester.pumpAndSettle();
    }
    await tapLine('화요일 ○○○2년 ○○○7년');
    await shot(tester, '07_notice_row');
    await tester.tap(find.byTooltip('Back to the whole photo').last);
    await tester.pumpAndSettle();
    await tapLine('품절');
    await shot(tester, '07b_sold_out');

    // Other app languages.
    final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
    Future<void> lang(String code) async {
      container.read(settingsProvider.notifier).update((s) => s.copyWith(uiLanguage: code));
      await tester.pumpAndSettle();
    }

    Navigator.of(tester.element(find.byType(Scaffold).first)).popUntil((r) => r.isFirst);
    await tester.pumpAndSettle();
    await tab('home');
    await lang('ja');
    await shot(tester, '10_home_ja');
    await tab('study');
    await tester.scrollUntilVisible(find.text('メニュー・注文'), 200);
    await tester.ensureVisible(find.text('メニュー・注文'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('メニュー・注文'));
    await tester.pumpAndSettle();
    await shot(tester, '11_deck_ja');
    await lang('vi');
    await tester.tap(find.byType(SignTile).at(1));
    await tester.pumpAndSettle();
    await shot(tester, '12_detail_vi');
    await lang('zh-Hans');
    await shot(tester, '13_detail_zh');

    Navigator.of(tester.element(find.byType(Scaffold).first)).popUntil((r) => r.isFirst);
    await tester.pumpAndSettle();
    await tab('home');
    await lang('vi');
    await shot(tester, '14_home_vi');
    await tab('profile');
    await tester.tap(find.byIcon(Icons.settings_outlined).first);
    await tester.pumpAndSettle();
    await shot(tester, '15_settings_vi');
    Navigator.of(tester.element(find.byType(Scaffold).first)).popUntil((r) => r.isFirst);
    await tester.pumpAndSettle();

    // New features, in Korean.
    await lang('ko');
    await shot(tester, '36_profile');

    // The main tabs in the dark theme the design is drawn in.
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    await shot(tester, '37_profile_dark');
    await tester.tap(find.byIcon(Icons.settings_outlined).first);
    await tester.pumpAndSettle();
    await shot(tester, '38_settings');
    Navigator.of(tester.element(find.byType(Scaffold).first)).popUntil((r) => r.isFirst);
    await tester.pumpAndSettle();
    await tab('home');
    await tester.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, 4000));
    await tester.pumpAndSettle();
    await shot(tester, '50_home');
    await tab('study');
    await tester.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, 4000));
    await tester.pumpAndSettle();
    await shot(tester, '51_study');
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();
    await tab('home');
    final nav = Navigator.of(tester.element(find.byType(Scaffold).first));
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 4000));
    await tester.pumpAndSettle();
    await shot(tester, '20_home_mission');
    await tab('study');
    await Scrollable.ensureVisible(tester.element(find.text('나의 간판 도감')), alignment: 0);
    await tester.pumpAndSettle();
    await shot(tester, '29_collection');
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -560));
    await tester.pumpAndSettle();
    await shot(tester, '29b_collection_list');
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 4000));
    await tester.pumpAndSettle();
    await tab('home');

    // Word book: a few signs saved and reviewed.
    final cards = container.read(allCardsProvider);
    final wb = container.read(wordbookProvider.notifier);
    WordEntry card(String ko) => wordFromCard(cards.firstWhere((c) => c.textKo == ko), 'ko', DateTime.now());
    for (final ko in ['품절', '환불', '출입금지', '영업시간', '할인']) {
      wb.save(card(ko));
    }
    wb.review('card:${cards.firstWhere((c) => c.textKo == '품절').id}', knew: false);
    wb.review('card:${cards.firstWhere((c) => c.textKo == '품절').id}', knew: false);
    wb.review('card:${cards.firstWhere((c) => c.textKo == '환불').id}', knew: true);
    for (var i = 0; i < 3; i++) {
      wb.review('card:${cards.firstWhere((c) => c.textKo == '영업시간').id}', knew: true);
    }
    nav.push(MaterialPageRoute<void>(builder: (_) => const WordbookPage()));
    await tester.pumpAndSettle();
    await shot(tester, '21_wordbook');
    nav.push(MaterialPageRoute<void>(builder: (_) => WordbookReviewPage(words: reviewOrder(container.read(wordbookProvider)))));
    await tester.pumpAndSettle();
    await shot(tester, '22_review');
    await tester.tap(find.text('뜻 보기'));
    await tester.pumpAndSettle();
    await shot(tester, '23_review_meaning');
    nav.popUntil((r) => r.isFirst);
    await tester.pumpAndSettle();

    // Finishing today's mission.
    final progress = container.read(progressProvider.notifier);
    for (var i = 0; container.read(missionStatsProvider).today < 20; i++) {
      progress.studyWord(cards[i].id);
    }
    // Into the confetti, before it has all fallen.
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/24_mission_complete.png'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('계속하기'));
    await tester.pumpAndSettle();
    nav.push(MaterialPageRoute<void>(builder: (_) => const ProgressPage()));
    await tester.pumpAndSettle();
    await shot(tester, '25_record');
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -600));
    await tester.pumpAndSettle();
    await shot(tester, '25b_record_badges');
    nav.popUntil((r) => r.isFirst);
    await tester.pumpAndSettle();

    // Photo check after taking a photo.
    final homeContext = tester.element(find.byType(Scaffold).first);
    showPhotoQualitySheet(homeContext, const [PhotoIssue.blurry, PhotoIssue.smallText]);
    await tester.pumpAndSettle();
    await shot(tester, '26_photo_check');
    await tester.tap(find.text('그대로 인식하기'));
    await tester.pumpAndSettle();
    showPhotoQualitySheet(homeContext, const [PhotoIssue.dark, PhotoIssue.unreadable]);
    await tester.pumpAndSettle();
    await shot(tester, '26b_photo_check_dark');
    await tester.tap(find.text('그대로 인식하기'));
    await tester.pumpAndSettle();

    // Forgotten password.
    showRecoveryCode(homeContext, 'K7QF-2M9X-HR4D-8WPA');
    await tester.pumpAndSettle();
    await shot(tester, '27_recovery_code');
    await tester.tap(find.byKey(const ValueKey('recovery-kept')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('완료'));
    await tester.pumpAndSettle();
    nav.push(MaterialPageRoute<void>(builder: (_) => const ResetPasswordPage()));
    await tester.pumpAndSettle();
    await shot(tester, '28_reset_password');
  }, skip: !enabled);
}
