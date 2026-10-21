import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sign_swipe/community/community_api.dart';
import 'package:sign_swipe/community/community_state.dart';
import 'package:sign_swipe/ui/screens/community/login_page.dart';

import '../support/pump_app.dart';

/// Signing in with an empty name or password says what is missing at once,
/// without asking the server (QA: it answered "Can't reach the community
/// server" first).
void main() {
  late int requests;

  Future<void> openLogin(WidgetTester tester) async {
    requests = 0;
    final client = MockClient((_) async {
      requests++;
      return http.Response('{"error":"Wrong name or password."}', 401);
    });
    await pumpApp(tester, overrides: [communityApiProvider.overrideWithValue(CommunityApi('http://test', client: client))]);
    tester.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute<void>(builder: (_) => const LoginPage()));
    await tester.pumpAndSettle();
  }

  testWidgets('empty fields: asked to fill them in, nothing sent', (tester) async {
    await openLogin(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Enter your name and password.'), findsOneWidget);
    expect(requests, 0);
  });

  testWidgets('a short password on sign-up: told the rule, nothing sent', (tester) async {
    await openLogin(tester);
    await tester.tap(find.text('Create an account'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'mina');
    await tester.enterText(find.byType(TextField).at(1), '123');
    await tester.tap(find.widgetWithText(FilledButton, 'Create an account'));
    await tester.pumpAndSettle();
    expect(find.text('Use at least 6 characters for the password.'), findsOneWidget);
    expect(requests, 0);
  });

  testWidgets('filled in, the server is asked', (tester) async {
    await openLogin(tester);
    await tester.enterText(find.byType(TextField).at(0), 'mina');
    await tester.enterText(find.byType(TextField).at(1), 'secret1');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(requests, 1);
  });
}
