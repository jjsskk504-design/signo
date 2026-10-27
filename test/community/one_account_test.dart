import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sign_swipe/community/community_api.dart';
import 'package:sign_swipe/community/community_state.dart';
import 'package:sign_swipe/ui/screens/community/login_page.dart';

import '../support/pump_app.dart';

/// Signing up again from a Claude account that already has a community name
/// (its sign-in on this phone was cleared): the answer names that account
/// and the page turns to signing in with it, the name filled in.
void main() {
  Future<void> openSignUp(WidgetTester tester, http.Response Function(http.Request) answer) async {
    await pumpApp(tester, overrides: [
      communityApiProvider.overrideWithValue(CommunityApi('', client: MockClient((r) async => answer(r)))),
    ]);
    tester.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute<void>(builder: (_) => const LoginPage()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create an account'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('login-name')), 'dhdhwh');
    await tester.enterText(find.byKey(const ValueKey('login-password')), 'secret1');
    await tester.tap(find.widgetWithText(FilledButton, 'Create an account'));
    await tester.pumpAndSettle();
  }

  test('the error carries the name the page sent', () async {
    final api = CommunityApi('', client: MockClient((_) async => http.Response('{"error":"one_account","name":"mina"}', 409)));
    await expectLater(
      api.signUp('other', 'secret1'),
      throwsA(isA<CommunityError>().having((e) => e.code, 'code', 'one_account').having((e) => e.name, 'name', 'mina')),
    );
  });

  testWidgets('this Claude account has a name: sign in with it, filled in', (tester) async {
    await openSignUp(tester, (_) => http.Response('{"error":"one_account","name":"mina"}', 409));
    expect(
      find.text('This Claude account already has the community name mina. Sign in with it, or reset the password with your recovery code.'),
      findsOneWidget,
    );
    expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget, reason: 'turned to signing in');
    expect(tester.widget<TextField>(find.byKey(const ValueKey('login-name'))).controller!.text, 'mina');
    expect(tester.widget<TextField>(find.byKey(const ValueKey('login-password'))).controller!.text, isEmpty);
    expect(find.byKey(const ValueKey('forgot-password')), findsOneWidget);
    // Something to know, not an error: not in the error red.
    expect(find.byKey(const ValueKey('login-notice')), findsOneWidget);
    final note = tester.widget<Text>(find.descendant(of: find.byKey(const ValueKey('login-notice')), matching: find.byType(Text)));
    final theme = Theme.of(tester.element(find.byKey(const ValueKey('login-notice'))));
    expect(note.style?.color, isNot(theme.colorScheme.error));
  });

  testWidgets('a name someone else has: told so, still signing up', (tester) async {
    await openSignUp(tester, (_) => http.Response('{"error":"name_taken"}', 409));
    expect(find.text('That name is already taken.'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Create an account'), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const ValueKey('login-name'))).controller!.text, 'dhdhwh');
  });

  testWidgets('a new person: signed up, shown the recovery code', (tester) async {
    await openSignUp(tester, (_) => http.Response('{"token":"t","user":{"id":7,"name":"dhdhwh"},"recoveryCode":"AAAA-BBBB-CCCC-DDDD"}', 201));
    expect(find.byKey(const ValueKey('recovery-code')), findsOneWidget);
    expect(find.text('AAAA-BBBB-CCCC-DDDD'), findsOneWidget);
  });
}
