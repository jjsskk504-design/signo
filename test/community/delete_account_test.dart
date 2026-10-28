import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sign_swipe/community/community_api.dart';
import 'package:sign_swipe/community/community_state.dart';
import 'package:sign_swipe/state/providers.dart';
import 'package:sign_swipe/ui/screens/community/delete_account_page.dart';

/// Leaving the community: what happens to the data is said first; nothing
/// is sent until the box is ticked, the password typed and the last
/// question answered; cancelling keeps everything; a wrong password or a
/// failure deletes nothing and says so; on success the account and this
/// device's learning data for it go (other accounts' stay) and the sign-in
/// page opens. On the smallest phone nothing overflows. Test accounts only.
void main() {
  late List<(String, Map<String, dynamic>)> calls;

  /// A stand-in server answering the delete with [reply].
  MockClient server(http.Response Function(Map<String, dynamic> body) reply) {
    calls = [];
    return MockClient((req) async {
      final body = req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>;
      calls.add((req.url.path, body));
      if (req.url.path == '/api/account/delete') return reply(body);
      return http.Response('{}', 404);
    });
  }

  http.Response byPassword(Map<String, dynamic> b) => b['password'] == 'secret123'
      ? http.Response('{"ok":true,"postsDeleted":1,"postsKept":2}', 200)
      : http.Response('{"error":"bad_password"}', 401);

  late SharedPreferences prefs;

  Future<ProviderContainer> open(WidgetTester tester, MockClient client) async {
    SharedPreferences.setMockInitialValues({
      'community.account.v1': jsonEncode({'id': 7, 'name': 'tester', 'token': 'a' * 64}),
      'wordbook.v1@member-7': '[]',
      'progress.v1@member-7': '{}',
      'wordbook.v1@member-9': '["other account"]',
      'wordbook.v1': '["this device without an account"]',
    });
    prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      communityApiProvider.overrideWith((ref) => CommunityApi('http://server', token: ref.watch(accountProvider)?.token, client: client)),
    ]);
    addTearDown(container.dispose);
    // The smallest phone: nothing may overflow.
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const DeleteAccountPage())),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return container;
  }

  /// Scrolls the page until [f] is built and in view (a small phone shows only part of it).
  Future<void> reveal(WidgetTester tester, Finder f) async {
    await tester.scrollUntilVisible(
      f,
      120,
      scrollable: find.descendant(of: find.byType(DeleteAccountPage), matching: find.byType(Scrollable)).first,
    );
    // Wholly in view, not just its edge, so a tap lands on it.
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
  }

  Future<bool> enabled(WidgetTester tester) async {
    await reveal(tester, find.byKey(const ValueKey('delete-account')));
    return tester.widget<FilledButton>(find.byKey(const ValueKey('delete-account'))).onPressed != null;
  }

  Future<void> fillIn(WidgetTester tester, String password) async {
    await reveal(tester, find.byKey(const ValueKey('delete-understood')));
    await tester.tap(find.byKey(const ValueKey('delete-understood')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('delete-password')), password);
    await tester.pumpAndSettle();
  }

  Future<void> deleteAndAnswer(WidgetTester tester, {required bool confirm}) async {
    expect(await enabled(tester), isTrue, reason: 'ticked, password typed');
    await tester.tap(find.byKey(const ValueKey('delete-account')));
    await tester.pumpAndSettle();
    expect(find.text('Delete your account?'), findsOneWidget, reason: 'asked once more');
    await tester.tap(find.byKey(ValueKey(confirm ? 'delete-confirm' : 'delete-cancel')));
    await tester.pumpAndSettle();
  }

  void expectKept(ProviderContainer c) {
    expect(c.read(accountProvider)?.name, 'tester');
    expect(prefs.getString('wordbook.v1@member-7'), '[]');
    expect(prefs.getString('progress.v1@member-7'), '{}');
  }

  testWidgets('says what happens to the data; the button waits for the tick and the password', (tester) async {
    await open(tester, server(byPassword));
    expect(find.text('What happens to your data'), findsOneWidget);
    expect(find.textContaining('Your posts are deleted with their photos.'), findsOneWidget);
    await reveal(tester, find.textContaining("This account's word book"));
    expect(find.textContaining("This account's word book"), findsOneWidget);
    expect(await enabled(tester), isFalse);
    await reveal(tester, find.byKey(const ValueKey('delete-understood')));
    await tester.tap(find.byKey(const ValueKey('delete-understood')));
    await tester.pumpAndSettle();
    expect(await enabled(tester), isFalse, reason: 'no password yet');
    await tester.enterText(find.byKey(const ValueKey('delete-password')), 'secret123');
    await tester.pumpAndSettle();
    expect(await enabled(tester), isTrue);
    // The warning colour, apart from the rest.
    final theme = Theme.of(tester.element(find.byKey(const ValueKey('delete-account'))));
    final style = tester.widget<FilledButton>(find.byKey(const ValueKey('delete-account'))).style!;
    expect(style.backgroundColor!.resolve({}), theme.colorScheme.error);
    expect(calls, isEmpty);
  });

  testWidgets('cancelling at the last question, or keeping the account: nothing sent, all kept', (tester) async {
    final c = await open(tester, server(byPassword));
    await fillIn(tester, 'secret123');
    await deleteAndAnswer(tester, confirm: false);
    expect(calls, isEmpty);
    expectKept(c);
    expect(find.byType(DeleteAccountPage), findsOneWidget);
    await reveal(tester, find.byKey(const ValueKey('delete-keep')));
    await tester.tap(find.byKey(const ValueKey('delete-keep')));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
    expect(calls, isEmpty);
    expectKept(c);
  });

  testWidgets('a wrong password: refused, said so, nothing deleted', (tester) async {
    final c = await open(tester, server(byPassword));
    await fillIn(tester, 'wrong-one');
    await deleteAndAnswer(tester, confirm: true);
    expect(calls.single.$2, {'password': 'wrong-one'});
    expect(find.text('Wrong password.'), findsOneWidget);
    expectKept(c);
    expect(find.byType(DeleteAccountPage), findsOneWidget);
  });

  for (final (code, message) in [
    ('delete_failed', "Your account couldn't be deleted. Nothing was changed. Try again."),
    ('delete_incomplete', 'Leaving stopped part-way. Some of your data may already be deleted, and your account is still here. Try again to finish.'),
  ]) {
    testWidgets('a failure on the server ($code): said so, never shown as done', (tester) async {
      final c = await open(tester, server((_) => http.Response('{"error":"$code"}', 500)));
      await fillIn(tester, 'secret123');
      await deleteAndAnswer(tester, confirm: true);
      expect(find.text(message), findsOneWidget);
      expect(find.text('Your account was deleted.'), findsNothing);
      expectKept(c);
    });
  }

  testWidgets("deleted: signed out, this account's learning data gone, others' kept, at the sign-in page", (tester) async {
    final c = await open(tester, server(byPassword));
    await fillIn(tester, 'secret123');
    await deleteAndAnswer(tester, confirm: true);
    expect(calls.single.$1, '/api/account/delete');
    expect(calls.single.$2, {'password': 'secret123'});
    expect(c.read(accountProvider), isNull);
    expect(prefs.getString('community.account.v1'), isNull);
    expect(prefs.getString('wordbook.v1@member-7'), isNull);
    expect(prefs.getString('progress.v1@member-7'), isNull);
    expect(prefs.getString('wordbook.v1@member-9'), '["other account"]', reason: "another account's");
    expect(prefs.getString('wordbook.v1'), '["this device without an account"]');
    expect(find.text('Your account was deleted.'), findsOneWidget);
    expect(find.byKey(const ValueKey('login-name')), findsOneWidget, reason: 'the sign-in page');
  });

  testWidgets('photos a copy of the app could not remove are told, not hidden', (tester) async {
    await open(tester, server((_) => http.Response('{"ok":true,"postsDeleted":2,"postsKept":0,"photosLeft":2}', 200)));
    await fillIn(tester, 'secret123');
    await deleteAndAnswer(tester, confirm: true);
    expect(find.text('Your account was deleted. 2 photo(s) could not be removed from this copy of the app.'), findsOneWidget);
  });

  test('a post kept after its author left is shown as such', () {
    expect(isGoneAuthor('deleted account'), isTrue);
    expect(isGoneAuthor('mina'), isFalse);
  });
}
