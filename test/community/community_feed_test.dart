import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:sign_swipe/community/community_api.dart';
import 'package:sign_swipe/community/community_state.dart';
import 'package:sign_swipe/ui/screens/community/new_post_page.dart';
import 'package:sign_swipe/ui/screens/community/post_page.dart';

import '../support/pump_app.dart';

/// The community tab against a small in-memory server: the feed with each
/// post's kind, words and counts, the category chips, likes, a post's page
/// (a view counted, comments added) and the write button's composer.
void main() {
  late List<Map<String, dynamic>> posts;
  late List<Map<String, dynamic>> comments;
  late List<String> requests;
  Map<String, dynamic>? created;

  Map<String, dynamic> post(int id, String category, String body, {int likes = 0, int comments = 0, int views = 0}) => {
        'id': id,
        'category': category,
        'body': body,
        'text': '',
        'meaning': '',
        'region': null,
        'image': '/img/$id.jpg',
        'created': DateTime.now().subtract(Duration(minutes: id * 5)).toUtc().toIso8601String(),
        'author': 'user$id',
        'likes': likes,
        'comments': comments,
        'views': views,
        'liked': false,
        'saved': false,
        'mine': false,
      };

  MockClient server() {
    posts = [
      post(1, 'question', 'What does 품절 mean?', likes: 3, comments: 1, views: 12),
      post(2, 'info', 'Signs near the station', likes: 5, views: 30),
      post(3, 'free', 'Hello from Busan'),
    ];
    comments = [
      {'id': 1, 'body': 'Sold out!', 'created': DateTime.now().toUtc().toIso8601String(), 'author': 'user2', 'mine': false},
    ];
    requests = [];
    created = null;
    return MockClient((req) async {
      requests.add('${req.method} ${req.url.path}${req.url.hasQuery ? '?${req.url.query}' : ''}');
      Map<String, dynamic> find(String id) => posts.firstWhere((p) => '${p['id']}' == id);
      http.Response ok(Object body, [int status = 200]) => http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});
      final path = req.url.path;
      final m = RegExp(r'^/api/posts/(\d+)(/\w+)?$').firstMatch(path);
      if (path == '/api/posts' && req.method == 'GET') {
        final c = req.url.queryParameters['category'];
        return ok({'posts': [for (final p in posts) if (c == null || p['category'] == c) p]});
      }
      if (path == '/api/posts' && req.method == 'POST') {
        created = jsonDecode(req.body) as Map<String, dynamic>;
        final p = post(9, created!['category'] as String, created!['body'] as String)..['mine'] = true;
        posts.insert(0, p);
        return ok({'post': p}, 201);
      }
      if (path == '/api/regions') return ok({'regions': <String>[]});
      if (m != null) {
        final p = find(m[1]!);
        switch ((req.method, m[2])) {
          case ('PUT', '/like'):
            p['liked'] = true;
            p['likes'] = (p['likes'] as int) + 1;
            return ok({'post': p});
          case ('POST', '/view'):
            p['views'] = (p['views'] as int) + 1;
            return ok({'post': p});
          case ('GET', '/comments'):
            return ok({'comments': comments});
          case ('POST', '/comments'):
            final c = {'id': comments.length + 1, 'body': (jsonDecode(req.body) as Map)['body'], 'created': DateTime.now().toUtc().toIso8601String(), 'author': 'mina', 'mine': true};
            comments.add(c);
            p['comments'] = (p['comments'] as int) + 1;
            return ok({'comment': c}, 201);
          case ('GET', null):
            return ok({'post': p});
        }
      }
      return ok({'error': 'not_found'}, 404);
    });
  }

  Future<void> openCommunity(WidgetTester tester, {bool signedIn = true}) async {
    final client = server();
    await pumpApp(
      tester,
      size: const Size(400, 1400),
      prefs: {if (signedIn) 'community.account.v1': jsonEncode({'id': 1, 'name': 'mina', 'token': 't' * 64})},
      overrides: [communityApiProvider.overrideWith((ref) => CommunityApi('http://server', token: ref.watch(accountProvider)?.token, client: client))],
    );
    await tester.tap(find.byKey(const ValueKey('tab-community')));
    await tester.pumpAndSettle();
  }

  Finder card(int id) => find.byKey(ValueKey('post-$id'));
  Finder inCard(int id, Finder f) => find.descendant(of: card(id), matching: f);

  testWidgets('the tab bar and the 학습 / 커뮤니티 tabs move between the two pages', (tester) async {
    await openCommunity(tester);
    expect(find.byKey(const ValueKey('community-banner')), findsOneWidget);
    expect(find.text('Share sign photos and help each other!'), findsOneWidget);
    // (The profile tab asks for the signed-in member's profile on its own.)
    expect(requests.where((r) => !r.startsWith('GET /api/profile')), ['GET /api/posts'], reason: 'the feed loads once it is open');

    await tester.tap(find.byKey(const ValueKey('section-study')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('difficulty-library')), findsOneWidget);
    expect(find.byKey(const ValueKey('community-banner')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('section-community')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('community-banner')), findsOneWidget);
  });

  testWidgets('each post shows its author, kind, words and real counts', (tester) async {
    await openCommunity(tester);
    for (final id in [1, 2, 3]) {
      await tester.ensureVisible(card(id));
    }
    expect(inCard(1, find.text('user1')), findsOneWidget);
    expect(inCard(1, find.text('Question')), findsOneWidget);
    expect(inCard(1, find.text('What does 품절 mean?')), findsOneWidget);
    expect(inCard(1, find.text('5 min ago')), findsOneWidget);
    expect(find.descendant(of: inCard(1, find.byKey(const ValueKey('post-like'))), matching: find.text('3')), findsOneWidget);
    expect(find.descendant(of: inCard(1, find.byKey(const ValueKey('post-comments'))), matching: find.text('1')), findsOneWidget);
    expect(find.descendant(of: inCard(1, find.byKey(const ValueKey('post-views'))), matching: find.text('12')), findsOneWidget);
    expect(inCard(2, find.text('Info')), findsOneWidget);
    expect(inCard(3, find.text('Chat')), findsOneWidget);
  });

  testWidgets('a category chip asks the server for that kind only; 전체 shows them all again', (tester) async {
    await openCommunity(tester);
    await tester.tap(find.byKey(const ValueKey('category-question')));
    await tester.pumpAndSettle();
    expect(requests.last, 'GET /api/posts?category=question');
    expect(card(1), findsOneWidget);
    expect(card(2), findsNothing);
    expect(card(3), findsNothing);

    await tester.tap(find.byKey(const ValueKey('category-all')));
    await tester.pumpAndSettle();
    expect(requests.last, 'GET /api/posts');
    expect(card(2), findsOneWidget);
  });

  testWidgets('a like counts at once', (tester) async {
    await openCommunity(tester);
    await tester.tap(inCard(2, find.byKey(const ValueKey('post-like'))));
    await tester.pumpAndSettle();
    expect(requests, contains('PUT /api/posts/2/like'));
    expect(find.descendant(of: inCard(2, find.byKey(const ValueKey('post-like'))), matching: find.text('6')), findsOneWidget);
  });

  testWidgets("a post's page counts the view, and a comment is added under it", (tester) async {
    await openCommunity(tester);
    await tester.tap(inCard(1, find.text('What does 품절 mean?')));
    await tester.pumpAndSettle();
    expect(find.byType(PostPage), findsOneWidget);
    expect(requests, contains('POST /api/posts/1/view'));
    expect(find.descendant(of: find.byKey(const ValueKey('views')), matching: find.text('13')), findsOneWidget);
    expect(find.text('Sold out!'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('comment-field')), 'Thanks!');
    await tester.tap(find.byKey(const ValueKey('comment-send')));
    await tester.pumpAndSettle();
    expect(requests, contains('POST /api/posts/1/comments'));
    expect(find.text('Thanks!'), findsOneWidget);

    // Back in the feed, the card has the new figures.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.descendant(of: inCard(1, find.byKey(const ValueKey('post-comments'))), matching: find.text('2')), findsOneWidget);
    expect(find.descendant(of: inCard(1, find.byKey(const ValueKey('post-views'))), matching: find.text('13')), findsOneWidget);
  });

  testWidgets('the write button opens the composer in the open category', (tester) async {
    await openCommunity(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('category-help')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('category-help')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('community-write')));
    await tester.pumpAndSettle();
    expect(find.byType(NewPostPage), findsOneWidget);
    final chip = tester.widget<ChoiceChip>(find.byKey(const ValueKey('new-post-category-help')));
    expect(chip.selected, isTrue);
  });

  testWidgets('the composer: a photo, a kind and words, then it is shared with them', (tester) async {
    server();
    final client = MockClient((req) async {
      requests.add('${req.method} ${req.url.path}');
      created = jsonDecode(req.body) as Map<String, dynamic>;
      return http.Response(jsonEncode({'post': post(9, created!['category'] as String, created!['body'] as String)}), 201);
    });
    final jpeg = Uint8List.fromList(img.encodeJpg(img.Image(width: 64, height: 48)));
    await pumpApp(
      tester,
      prefs: {'community.account.v1': jsonEncode({'id': 1, 'name': 'mina', 'token': 't' * 64})},
      overrides: [communityApiProvider.overrideWith((ref) => CommunityApi('http://server', token: ref.watch(accountProvider)?.token, client: client))],
    );
    tester.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute<bool>(builder: (_) => NewPostPage(photo: jpeg)));
    // The photo is cleaned on another isolate.
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));
    await tester.pumpAndSettle();

    ButtonStyleButton share() => tester.widget<ButtonStyleButton>(find.byKey(const ValueKey('post-share')));
    await tester.ensureVisible(find.byKey(const ValueKey('privacy-check')));
    await tester.tap(find.byKey(const ValueKey('privacy-check')));
    await tester.pumpAndSettle();
    expect(share().onPressed, isNull, reason: 'nothing said about it yet');

    await tester.tap(find.byKey(const ValueKey('new-post-category-info')));
    await tester.enterText(find.byKey(const ValueKey('new-post-words')), 'A bakery sign');
    await tester.pumpAndSettle();
    expect(share().onPressed, isNotNull);
    await tester.ensureVisible(find.byKey(const ValueKey('post-share')));
    await tester.tap(find.byKey(const ValueKey('post-share')));
    await tester.pumpAndSettle();
    expect(requests.last, 'POST /api/posts');
    expect(created!['category'], 'info');
    expect(created!['body'], 'A bakery sign');
    expect((created!['image'] as String).isNotEmpty, isTrue);
    expect(find.byType(NewPostPage), findsNothing);
  });

  testWidgets('signed out, the feed still shows, and liking asks to sign in', (tester) async {
    await openCommunity(tester, signedIn: false);
    expect(card(1), findsOneWidget);
    await tester.tap(inCard(1, find.byKey(const ValueKey('post-like'))));
    await tester.pumpAndSettle();
    expect(requests.where((r) => r.contains('/like')), isEmpty);
    expect(find.widgetWithText(FilledButton, 'Sign in'), findsWidgets);
  });

  testWidgets('no overflow on a small phone', (tester) async {
    final client = server();
    await pumpApp(
      tester,
      size: const Size(320, 700),
      overrides: [communityApiProvider.overrideWith((ref) => CommunityApi('http://server', client: client))],
    );
    await tester.tap(find.byKey(const ValueKey('tab-community')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('community-banner')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tab-study')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(ProviderScope), findsOneWidget);
  });
}
