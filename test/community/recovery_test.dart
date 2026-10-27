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

void main() {
  late List<(String, Map<String, dynamic>)> calls;

  Future<ProviderContainer> pump(WidgetTester tester, MockClient client) async {
    SharedPreferences.setMockInitialValues({});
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

  MockClient server() {
    calls = [];
    return MockClient((req) async {
      final body = req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>;
      calls.add((req.url.path, body));
      final user = {'id': 7, 'name': 'mina'};
      switch (req.url.path) {
        case '/api/auth/signup':
          return http.Response(jsonEncode({'token': 'a' * 64, 'user': user, 'recoveryCode': 'K7QF-2M9X-HR4D-8WPA'}), 201);
        case '/api/auth/reset':
          if (body['recoveryCode'] != 'K7QF-2M9X-HR4D-8WPA') {
            return http.Response(jsonEncode({'error': 'bad_recovery'}), 401);
          }
          return http.Response(jsonEncode({'token': 'b' * 64, 'user': user, 'recoveryCode': 'NEW2-CODE-ABCD-EFGH'}), 200);
      }
      return http.Response('{}', 404);
    });
  }

  testWidgets('sign-up shows the recovery code once and waits until it is kept', (tester) async {
    final c = await pump(tester, server());
    await tester.tap(find.text('Create an account').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('login-name')), 'mina');
    await tester.enterText(find.byKey(const ValueKey('login-password')), 'secret-1');
    await tester.tap(find.widgetWithText(FilledButton, 'Create an account'));
    await tester.pumpAndSettle();

    expect(find.text('K7QF-2M9X-HR4D-8WPA'), findsOneWidget);
    final done = find.widgetWithText(FilledButton, 'Done');
    expect(tester.widget<FilledButton>(done).onPressed, isNull, reason: 'closes only after confirming');
    await tester.tap(find.byKey(const ValueKey('recovery-kept')));
    await tester.pumpAndSettle();
    await tester.tap(done);
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
    expect(c.read(accountProvider)?.name, 'mina');
  });

  testWidgets('forgot password by recovery code: a wrong code is refused, the right one signs in with a new code', (tester) async {
    final c = await pump(tester, server());
    await tester.tap(find.byKey(const ValueKey('forgot-password')));
    await tester.pumpAndSettle();
    // The email way first; the recovery code is one tap away.
    await tester.tap(find.byKey(const ValueKey('forgot-recovery')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('reset-name')), 'mina');
    await tester.enterText(find.byKey(const ValueKey('reset-code')), 'WRONG-CODE');
    await tester.enterText(find.byKey(const ValueKey('reset-password')), 'new-pass-1');
    await tester.tap(find.text('Set new password'));
    await tester.pumpAndSettle();
    expect(find.text('Wrong name or recovery code.'), findsOneWidget);
    expect(c.read(accountProvider), isNull);

    await tester.enterText(find.byKey(const ValueKey('reset-code')), 'K7QF-2M9X-HR4D-8WPA');
    await tester.tap(find.text('Set new password'));
    await tester.pumpAndSettle();
    expect(calls.last.$2, {'name': 'mina', 'recoveryCode': 'K7QF-2M9X-HR4D-8WPA', 'password': 'new-pass-1'});
    // The used code is retired: the new one is shown.
    expect(find.text('NEW2-CODE-ABCD-EFGH'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('recovery-kept')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget, reason: 'back where sign-in was asked for');
    expect(c.read(accountProvider)?.token, 'b' * 64);
  });
}
