import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:sign_swipe/community/community_api.dart';
import 'package:sign_swipe/community/community_state.dart';
import 'package:sign_swipe/community/profile.dart';

import '../support/pump_app.dart';

/// The profile: the signed-in member's real photo, nickname (else the
/// account name, never a made-up one), account name and bio beside the level
/// and XP; edited only when signed in (the sign-in page first, then back to
/// the editor); saved on a stand-in server that keeps it across restarts;
/// wrong input, a taken nickname, a bad picture or a failed save said so;
/// cancelling changes nothing; signing out leaves nothing of the member.
void main() {
  /// A stand-in server keeping each test account's profile, by token.
  late Map<String, Map<String, dynamic>> profiles;
  late List<String> requests;
  final minaToken = 'a' * 64;

  void resetServer() {
    profiles = {
      minaToken: {'id': 7, 'name': 'mina', 'nickname': null, 'bio': '', 'avatar': null},
    };
    requests = [];
  }

  MockClient server() => MockClient((req) async {
        requests.add('${req.method} ${req.url.path}');
        http.Response json(Object o, [int status = 200]) => http.Response(jsonEncode(o), status, headers: {'content-type': 'application/json; charset=utf-8'});
        final token = (req.headers['Authorization'] ?? '').replaceFirst('Bearer ', '');
        final me = profiles[token];
        final body = req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>;
        Map<String, dynamic> shown(Map<String, dynamic> p) => {...p, 'displayName': p['nickname'] ?? p['name']};
        switch ('${req.method} ${req.url.path}') {
          case 'POST /api/auth/login':
            return body['name'] == 'mina' && body['password'] == 'secret123'
                ? json({'token': minaToken, 'user': {'id': 7, 'name': 'mina'}})
                : json({'error': 'bad_login'}, 401);
          case 'GET /api/posts':
            return json({'posts': []});
        }
        if (req.url.path == '/api/auth/logout' && me != null) {
          profiles.remove(token);
          return json({'ok': true});
        }
        if (me == null) return json({'error': 'login_required'}, 401);
        switch ('${req.method} ${req.url.path}') {
          case 'GET /api/profile':
            return json({'profile': shown(me)});
          case 'PUT /api/profile':
            if (body['nickname'] == 'Taken') return json({'error': 'nickname_taken'}, 409);
            if (body['nickname'] == 'Broken') return json({'error': 'server_error'}, 500);
            me['nickname'] = (body['nickname'] as String).isEmpty ? null : body['nickname'];
            me['bio'] = body['bio'];
            return json({'profile': shown(me)});
          case 'PUT /api/profile/avatar':
            final bytes = base64Decode(body['image'] as String);
            if (bytes[0] != 0xff || bytes[1] != 0xd8) return json({'error': 'image'}, 400);
            me['avatar'] = '/uploads/avatar-${requests.length}.jpg';
            return json({'profile': shown(me)});
          case 'DELETE /api/profile/avatar':
            me['avatar'] = null;
            return json({'profile': shown(me)});
        }
        return json({'error': 'not_found'}, 404);
      });

  /// A PNG of [w] × [h], as a gallery might give.
  Uint8List png(int w, int h) => Uint8List.fromList(img.encodePng(img.Image(width: w, height: h)..clear(img.ColorRgb8(200, 255, 80))));

  late Uint8List? nextPick;
  late List<ImageSource> picks;

  Future<void> open(WidgetTester tester, {bool signedIn = true, MockClient? client, Size size = const Size(400, 1400)}) async {
    picks = [];
    await pumpApp(
      tester,
      size: size,
      prefs: {
        'settings.v1': '{"onboarded":true,"haptics":false}',
        if (signedIn) 'community.account.v1': jsonEncode({'id': 7, 'name': 'mina', 'token': minaToken}),
      },
      overrides: [
        communityApiProvider.overrideWith((ref) => CommunityApi('http://server', token: ref.watch(accountProvider)?.token, client: client ?? server())),
        profilePhotoPickerProvider.overrideWithValue((source) async {
          picks.add(source);
          return nextPick;
        }),
      ],
    );
    await tester.tap(find.byKey(const ValueKey('tab-profile')));
    await tester.pumpAndSettle();
  }

  Future<void> edit(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(const ValueKey('profile-edit')));
    await tester.tap(find.byKey(const ValueKey('profile-edit')));
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(const ValueKey('profile-save')));
    await tester.tap(find.byKey(const ValueKey('profile-save')));
    await tester.pumpAndSettle();
  }

  String text(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(ValueKey(key))).data!;

  setUp(() {
    resetServer();
    nextPick = null;
  });

  test('a chosen picture becomes a 512 px square JPEG; anything else is refused', () {
    final out = prepareAvatar(png(1200, 800));
    expect(out.sublist(0, 2), [0xff, 0xd8], reason: 'a JPEG');
    final back = img.decodeJpg(out)!;
    expect([back.width, back.height], [512, 512]);
    expect(img.decodeJpg(prepareAvatar(png(100, 300)))!.width, 100, reason: 'small ones are not blown up');
    expect(() => prepareAvatar(Uint8List.fromList(utf8.encode('not a picture'))), throwsA(isA<AvatarError>()));
    expect(() => prepareAvatar(Uint8List(0)), throwsA(isA<AvatarError>()));
    expect(() => prepareAvatar(Uint8List(maxAvatarSourceBytes + 1)), throwsA(isA<AvatarError>().having((e) => e.message, 'message', contains('15 MB'))));
  });

  testWidgets("a new member: the account name, not a made-up one; the level and XP still there", (tester) async {
    await open(tester);
    expect(text(tester, 'profile-display-name'), 'mina');
    expect(text(tester, 'profile-handle'), '@mina');
    expect(text(tester, 'profile-bio-text'), 'No bio yet.');
    expect(find.byKey(const ValueKey('profile-avatar-default')), findsOneWidget);
    expect(find.text('Level 1'), findsOneWidget);
    expect(find.text('0 / 100 XP'), findsOneWidget);
  });

  testWidgets('photo, nickname and bio saved and shown at once; kept after the app starts again', (tester) async {
    await open(tester);
    await edit(tester);
    expect(text(tester, 'profile-account-name'), '@mina');
    nextPick = png(900, 600);
    await tester.tap(find.byKey(const ValueKey('profile-photo-gallery')));
    await tester.pumpAndSettle();
    expect(picks, [ImageSource.gallery]);
    expect(find.byKey(const ValueKey('profile-avatar-new')), findsNWidgets(2), reason: 'the round preview and the card preview');
    await tester.enterText(find.byKey(const ValueKey('profile-nickname')), '  Sign Hunter ');
    await tester.enterText(find.byKey(const ValueKey('profile-bio')), '서울에서 간판을 읽어요.');
    await tester.pumpAndSettle();
    final preview = find.byKey(const ValueKey('profile-preview'));
    expect(find.descendant(of: preview, matching: find.text('Sign Hunter')), findsOneWidget);
    expect(find.descendant(of: preview, matching: find.text('서울에서 간판을 읽어요.')), findsOneWidget);
    await save(tester);
    expect(requests.where((r) => r.startsWith('PUT')), ['PUT /api/profile/avatar', 'PUT /api/profile']);
    expect(find.text('Your profile was saved.'), findsOneWidget);
    expect(text(tester, 'profile-display-name'), 'Sign Hunter');
    expect(text(tester, 'profile-handle'), '@mina', reason: 'the account name is not the nickname');
    expect(text(tester, 'profile-bio-text'), '서울에서 간판을 읽어요.');
    expect(find.byKey(const ValueKey('profile-avatar-saved')), findsOneWidget);

    // The app starts again: the profile comes back from the server.
    await tester.pumpWidget(const SizedBox());
    await open(tester);
    expect(text(tester, 'profile-display-name'), 'Sign Hunter');
    expect(text(tester, 'profile-bio-text'), '서울에서 간판을 읽어요.');
    expect(find.byKey(const ValueKey('profile-avatar-saved')), findsOneWidget);
  });

  testWidgets('back to the default picture', (tester) async {
    profiles[minaToken]!['avatar'] = '/uploads/avatar-old.jpg';
    await open(tester);
    await edit(tester);
    await tester.tap(find.byKey(const ValueKey('profile-photo-default')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('profile-avatar-default')), findsWidgets);
    await save(tester);
    expect(requests, contains('DELETE /api/profile/avatar'));
    expect(profiles[minaToken]!['avatar'], isNull);
    expect(find.byKey(const ValueKey('profile-avatar-default')), findsOneWidget);
  });

  testWidgets('wrong input, a taken nickname, a bad picture or a failed save: said so, nothing shown as saved', (tester) async {
    await open(tester);
    await edit(tester);
    await tester.enterText(find.byKey(const ValueKey('profile-nickname')), '    ');
    await save(tester);
    expect(find.text('A nickname cannot be only spaces.'), findsOneWidget);
    expect(requests.where((r) => r.startsWith('PUT')), isEmpty, reason: 'checked before asking the server');

    await tester.enterText(find.byKey(const ValueKey('profile-nickname')), 'Taken');
    await save(tester);
    expect(find.text('That nickname is already in use.'), findsOneWidget);
    expect(find.byKey(const ValueKey('profile-save')), findsOneWidget, reason: 'still editing');

    await tester.enterText(find.byKey(const ValueKey('profile-nickname')), 'Broken');
    await save(tester);
    expect(find.text('Something went wrong. Try again.'), findsOneWidget);
    expect(find.text('Your profile was saved.'), findsNothing);

    nextPick = Uint8List.fromList(utf8.encode('a text file, not a picture'));
    await tester.tap(find.byKey(const ValueKey('profile-photo-gallery')));
    await tester.pumpAndSettle();
    expect(find.text("This file can't be used as a photo. Choose a JPG, PNG or WebP picture."), findsOneWidget);
    expect(find.byKey(const ValueKey('profile-avatar-new')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('profile-cancel')));
    await tester.pumpAndSettle();
    expect(text(tester, 'profile-display-name'), 'mina', reason: 'nothing changed');
    expect(profiles[minaToken]!['nickname'], isNull);
  });

  testWidgets('cancelling sends nothing', (tester) async {
    await open(tester);
    await edit(tester);
    nextPick = png(300, 300);
    await tester.tap(find.byKey(const ValueKey('profile-photo-camera')));
    await tester.pumpAndSettle();
    expect(picks, [ImageSource.camera]);
    await tester.enterText(find.byKey(const ValueKey('profile-nickname')), 'Someone Else');
    await tester.tap(find.byKey(const ValueKey('profile-cancel')));
    await tester.pumpAndSettle();
    expect(requests.where((r) => !r.startsWith('GET')), isEmpty);
    expect(text(tester, 'profile-display-name'), 'mina');
  });

  testWidgets('signed out: no one shown; editing asks to sign in, then opens the editor', (tester) async {
    await open(tester, signedIn: false);
    expect(find.byKey(const ValueKey('profile-signed-out')), findsOneWidget);
    expect(find.byKey(const ValueKey('profile-display-name')), findsNothing);
    await edit(tester);
    expect(find.byKey(const ValueKey('login-name')), findsOneWidget, reason: 'the sign-in page');
    await tester.enterText(find.byKey(const ValueKey('login-name')), 'mina');
    await tester.enterText(find.byKey(const ValueKey('login-password')), 'secret123');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('profile-nickname')), findsOneWidget, reason: 'back to what was meant: the editor');
    expect(text(tester, 'profile-account-name'), '@mina');
  });

  testWidgets("signing out leaves nothing of the member's profile", (tester) async {
    profiles[minaToken]!..['nickname'] = 'Sign Hunter'..['bio'] = 'secret plans';
    await open(tester);
    expect(text(tester, 'profile-display-name'), 'Sign Hunter');
    final container = ProviderScope.containerOf(tester.element(find.byKey(const ValueKey('profile-card'))));
    await container.read(accountProvider.notifier).signedOutHere();
    await tester.pumpAndSettle();
    expect(find.text('Sign Hunter'), findsNothing);
    expect(find.text('secret plans'), findsNothing);
    expect(find.byKey(const ValueKey('profile-signed-out')), findsOneWidget);
    expect(container.read(myProfileProvider).valueOrNull, isNull);
  });

  testWidgets('a profile that cannot be loaded is said so, never filled in', (tester) async {
    await open(tester, client: MockClient((req) async => req.url.path == '/api/profile' ? http.Response('{"error":"server_error"}', 500) : http.Response('{"posts":[]}', 200)));
    expect(find.byKey(const ValueKey('profile-load-error')), findsOneWidget);
    expect(find.byKey(const ValueKey('profile-display-name')), findsNothing);
  });

  testWidgets('the editor fits the smallest phone', (tester) async {
    await open(tester, size: const Size(320, 568));
    await edit(tester);
    for (final key in ['profile-photo-gallery', 'profile-photo-camera', 'profile-nickname', 'profile-bio', 'profile-cancel', 'profile-save']) {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      final r = tester.getRect(find.byKey(ValueKey(key)));
      expect(r.left >= 0 && r.right <= 320, isTrue, reason: key);
    }
  });

  testWidgets('signed in: sign out (after asking) and delete account are on the profile', (tester) async {
    await open(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('profile-sign-out')));
    expect(find.byKey(const ValueKey('profile-delete-account')), findsOneWidget);

    // Cancelling keeps the member signed in.
    await tester.tap(find.byKey(const ValueKey('profile-sign-out')));
    await tester.pumpAndSettle();
    expect(find.text('Sign out?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(text(tester, 'profile-display-name'), 'mina');
    expect(requests, isNot(contains('POST /api/auth/logout')));

    await tester.tap(find.byKey(const ValueKey('profile-sign-out')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('profile-sign-out-confirm')));
    await tester.pumpAndSettle();
    expect(requests, contains('POST /api/auth/logout'), reason: 'the sign-in ended on the server too');
    expect(find.text('You signed out.'), findsOneWidget);
    expect(find.byKey(const ValueKey('profile-signed-out')), findsOneWidget);
    expect(find.text('mina'), findsNothing, reason: 'nothing of the member left');
    expect(find.byKey(const ValueKey('profile-sign-out')), findsNothing);
    expect(find.byKey(const ValueKey('profile-delete-account')), findsNothing);
    final container = ProviderScope.containerOf(tester.element(find.byKey(const ValueKey('profile-card'))));
    expect(container.read(accountProvider), isNull);
  });

  testWidgets('signing out with no connection still signs out here', (tester) async {
    await open(tester, client: MockClient((req) async {
      if (req.url.path == '/api/auth/logout') throw Exception('offline');
      if (req.url.path == '/api/profile') return http.Response(jsonEncode({'profile': {'id': 7, 'name': 'mina', 'nickname': null, 'bio': '', 'avatar': null}}), 200);
      return http.Response('{"posts":[]}', 200);
    }));
    await tester.ensureVisible(find.byKey(const ValueKey('profile-sign-out')));
    await tester.tap(find.byKey(const ValueKey('profile-sign-out')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('profile-sign-out-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('profile-signed-out')), findsOneWidget);
  });

  testWidgets('delete account opens the leaving page (nothing deleted until its last step)', (tester) async {
    await open(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('profile-delete-account')));
    await tester.tap(find.byKey(const ValueKey('profile-delete-account')));
    await tester.pumpAndSettle();
    expect(find.text('What happens to your data'), findsOneWidget);
    expect(requests.where((r) => r.contains('/api/account/delete')), isEmpty);
    await tester.ensureVisible(find.byKey(const ValueKey('delete-keep')));
    await tester.tap(find.byKey(const ValueKey('delete-keep')));
    await tester.pumpAndSettle();
    expect(text(tester, 'profile-display-name'), 'mina', reason: 'kept');
  });
}
