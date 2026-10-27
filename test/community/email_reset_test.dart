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
import 'package:sign_swipe/ui/screens/community/login_page.dart';

/// Forgot the password, by email: the address, the code sent to it, the new
/// password twice; the same words whether or not the address has an
/// account; this device signed out afterwards and back at the sign-in page.
/// An email added at sign-up is confirmed with a code. A server without
/// email says so and points to the recovery code. (A stand-in server.)
void main() {
  late List<(String, Map<String, dynamic>)> calls;
  const sameAnswer =
      'If this email is verified for an account, a reset code has been sent. Enter it within 15 minutes. Check your spam folder too.';

  MockClient server({bool email = true}) {
    calls = [];
    return MockClient((req) async {
      final body = req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>;
      calls.add((req.url.path, body));
      http.Response json(Object o, [int status = 200]) => http.Response(jsonEncode(o), status);
      if (!email && (req.url.path.startsWith('/api/auth/forgot') || req.url.path.startsWith('/api/auth/email'))) {
        return json({'error': 'email_not_configured'}, 503);
      }
      switch (req.url.path) {
        case '/api/auth/signup':
          return json({'token': 'a' * 64, 'user': {'id': 7, 'name': 'mina'}, 'recoveryCode': 'K7QF-2M9X-HR4D-8WPA'}, 201);
        case '/api/auth/email':
          return json({'sent': true, 'minutes': 15});
        case '/api/auth/email/verify':
          return body['code'] == 'MAIL-CODE' ? json({'email': 'mina@example.com'}) : json({'error': 'bad_code'}, 400);
        case '/api/auth/forgot':
          return json({'sent': true, 'minutes': 15});
        case '/api/auth/forgot/verify':
          return body['code'] == 'K7QF-2M9X' ? json({'resetToken': 'c' * 64, 'minutes': 10}) : json({'error': 'bad_code'}, 400);
        case '/api/auth/forgot/reset':
          return json({'ok': true});
        case '/api/auth/logout':
          return json({'error': 'login_required'}, 401);
      }
      return http.Response('{}', 404);
    });
  }

  Future<ProviderContainer> pump(WidgetTester tester, MockClient client, {bool signedIn = false}) async {
    SharedPreferences.setMockInitialValues({
      if (signedIn) 'community.account.v1': jsonEncode({'id': 7, 'name': 'mina', 'token': 'a' * 64}),
    });
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      communityApiProvider.overrideWith((ref) => CommunityApi('http://server', token: ref.watch(accountProvider)?.token, client: client)),
    ]);
    addTearDown(container.dispose);
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<bool>(builder: (_) => const LoginPage())),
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

  Future<void> openForgot(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('forgot-password')));
    await tester.pumpAndSettle();
  }

  Future<void> act(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('forgot-action')));
    await tester.pumpAndSettle();
  }

  testWidgets('by email: the code, then the new password twice; signed out, back at sign-in', (tester) async {
    final c = await pump(tester, server(), signedIn: true);
    await openForgot(tester);
    expect(find.text('Forgot password'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('forgot-email')), 'not-an-email');
    await act(tester);
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(calls, isEmpty, reason: 'checked before asking the server');

    await tester.enterText(find.byKey(const ValueKey('forgot-email')), 'mina@example.com');
    await act(tester);
    expect(calls.last.$1, '/api/auth/forgot');
    expect(calls.last.$2, {'email': 'mina@example.com'});
    expect(find.text(sameAnswer), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('forgot-code')), 'WRONG-ONE');
    await act(tester);
    expect(find.text('The code is wrong or has expired. Check it, or ask for a new code.'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('forgot-code')), 'K7QF-2M9X');
    await act(tester);
    expect(calls.last.$1, '/api/auth/forgot/verify');
    expect(calls.last.$2, {'email': 'mina@example.com', 'code': 'K7QF-2M9X'});

    await tester.enterText(find.byKey(const ValueKey('forgot-password')), 'newpass1');
    await tester.enterText(find.byKey(const ValueKey('forgot-confirm')), 'newpass2');
    await act(tester);
    expect(find.text('The passwords do not match.'), findsOneWidget);
    expect(calls.where((c) => c.$1 == '/api/auth/forgot/reset'), isEmpty);

    await tester.enterText(find.byKey(const ValueKey('forgot-confirm')), 'newpass1');
    await act(tester);
    expect(calls.firstWhere((c) => c.$1 == '/api/auth/forgot/reset').$2, {'resetToken': 'c' * 64, 'password': 'newpass1'});
    expect(c.read(accountProvider), isNull, reason: 'every sign-in ended, this one too');
    expect(find.text('Your password was changed. Sign in with the new password.'), findsOneWidget);
    expect(find.byKey(const ValueKey('login-name')), findsOneWidget, reason: 'back at sign-in');
  });

  testWidgets('any address gets the same words; the code can be sent again', (tester) async {
    await pump(tester, server());
    await openForgot(tester);
    await tester.enterText(find.byKey(const ValueKey('forgot-email')), 'nobody@example.com');
    await act(tester);
    expect(find.text(sameAnswer), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('forgot-resend')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == '/api/auth/forgot'), hasLength(2));
  });

  testWidgets('a server without email says so and points to the recovery code', (tester) async {
    await pump(tester, server(email: false));
    await openForgot(tester);
    await tester.enterText(find.byKey(const ValueKey('forgot-email')), 'mina@example.com');
    await act(tester);
    expect(find.text("Password reset by email isn't set up on this server yet. Use your recovery code instead."), findsOneWidget);
    expect(find.byKey(const ValueKey('forgot-code')), findsNothing, reason: 'nothing pretended to be sent');
    expect(tester.widget<FilledButton>(find.byKey(const ValueKey('forgot-action'))).onPressed, isNull);
    await tester.tap(find.byKey(const ValueKey('forgot-recovery')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reset-code')), findsOneWidget);
  });

  testWidgets('an email given at sign-up is confirmed with the code sent to it', (tester) async {
    final c = await pump(tester, server());
    await tester.tap(find.text('Create an account').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('login-name')), 'mina');
    await tester.enterText(find.byKey(const ValueKey('login-password')), 'secret-1');
    await tester.enterText(find.byKey(const ValueKey('login-email')), 'mina@example.com');
    await tester.tap(find.widgetWithText(FilledButton, 'Create an account'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('recovery-kept')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    expect(calls.last.$1, '/api/auth/email');
    expect(calls.last.$2, {'email': 'mina@example.com', 'password': 'secret-1'});
    expect(find.text('Enter the code sent to mina@example.com. It works for 15 minutes.'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('verify-email-code')), 'WRONG');
    await tester.tap(find.byKey(const ValueKey('verify-email-submit')));
    await tester.pumpAndSettle();
    expect(find.text('The code is wrong or has expired. Check it, or ask for a new code.'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('verify-email-code')), 'MAIL-CODE');
    await tester.tap(find.byKey(const ValueKey('verify-email-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Email verified: mina@example.com'), findsOneWidget);
    expect(c.read(accountProvider)?.name, 'mina');
  });

  testWidgets('sign-up with an address that is not one: said before anything is made', (tester) async {
    await pump(tester, server());
    await tester.tap(find.text('Create an account').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('login-name')), 'mina');
    await tester.enterText(find.byKey(const ValueKey('login-password')), 'secret-1');
    await tester.enterText(find.byKey(const ValueKey('login-email')), 'mina@');
    await tester.tap(find.widgetWithText(FilledButton, 'Create an account'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(calls, isEmpty);
  });
}
