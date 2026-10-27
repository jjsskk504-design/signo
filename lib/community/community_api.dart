import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// A signed-in community member.
class Member {
  const Member({required this.id, required this.name, required this.token});

  final int id;
  final String name;

  /// Bearer token for the community server.
  final String token;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'token': token};

  factory Member.fromJson(Map<String, dynamic> json) =>
      Member(id: json['id'] as int, name: json['name'] as String, token: json['token'] as String);
}

/// What a post is, as the server names it.
enum PostCategory {
  question('Question'),
  help('Help me'),
  info('Info'),
  free('Chat');

  const PostCategory(this.label);

  /// The l10n key of its name.
  final String label;

  static PostCategory of(String? name) => values.where((c) => c.name == name).firstOrNull ?? free;
}

/// A shared sign photo: what kind of post it is, the poster's own words,
/// the text on the sign and what it means.
class Post {
  const Post({
    required this.id,
    required this.text,
    required this.meaning,
    required this.region,
    required this.imageUrl,
    required this.created,
    required this.author,
    required this.likes,
    required this.comments,
    required this.liked,
    required this.saved,
    required this.mine,
    this.category = PostCategory.free,
    this.body = '',
    this.views = 0,
  });

  final int id;

  /// The text on the sign; empty when the poster asks what it says.
  final String text;
  final String meaning;
  final String? region;

  /// Absolute URL of the photo (stored without location data).
  final String imageUrl;
  final DateTime created;
  final String author;
  final int likes;
  final int comments;
  final bool liked;
  final bool saved;
  final bool mine;
  final PostCategory category;

  /// The poster's own words: a question, a note.
  final String body;

  /// How many times the post was opened.
  final int views;

  /// The line a list shows for it: the poster's words, else the sign's text.
  String get title => body.isNotEmpty ? body : text;

  Post copyWith({int? comments, int? views}) => Post(
        id: id, text: text, meaning: meaning, region: region, imageUrl: imageUrl, created: created, author: author,
        likes: likes, comments: comments ?? this.comments, liked: liked, saved: saved, mine: mine,
        category: category, body: body, views: views ?? this.views,
      );

  factory Post.fromJson(Map<String, dynamic> j, String base) => Post(
        id: j['id'] as int,
        text: j['text'] as String,
        meaning: j['meaning'] as String,
        region: j['region'] as String?,
        imageUrl: '$base${j['image']}',
        created: DateTime.parse(j['created'] as String).toLocal(),
        author: j['author'] as String,
        likes: j['likes'] as int,
        comments: j['comments'] as int,
        liked: j['liked'] as bool,
        saved: j['saved'] as bool,
        mine: j['mine'] as bool,
        // Servers from before categories send none of these.
        category: PostCategory.of(j['category'] as String?),
        body: j['body'] as String? ?? '',
        views: j['views'] as int? ?? 0,
      );
}

class Comment {
  const Comment({required this.id, required this.body, required this.created, required this.author, required this.mine});

  final int id;
  final String body;
  final DateTime created;
  final String author;
  final bool mine;

  factory Comment.fromJson(Map<String, dynamic> j) => Comment(
        id: j['id'] as int,
        body: j['body'] as String,
        created: DateTime.parse(j['created'] as String).toLocal(),
        author: j['author'] as String,
        mine: j['mine'] as bool,
      );
}

enum PostSort { latest, popular }

/// The author the server shows on posts kept after their author left.
const goneAuthor = 'deleted account';

/// Whether [author] is that left author (shown as "Deleted account").
bool isGoneAuthor(String author) => author == goneAuthor;

/// What went wrong talking to the server, as an l10n key.
class CommunityError implements Exception {
  const CommunityError(this.code, [this.status = 0, this.name]);

  /// The server's error code, or `offline` when it could not be reached.
  final String code;
  final int status;

  /// For `one_account`: the community name this Claude account already has.
  final String? name;

  String get message => switch (code) {
        'offline' => "Can't reach the community server. Check your connection and try again.",
        'login_required' => 'Sign in to do this.',
        'bad_login' => 'Wrong name or password.',
        'bad_recovery' => 'Wrong name or recovery code.',
        'bad_password' => 'Wrong password.',
        'too_many_tries' => 'Too many tries. Wait 15 minutes and try again.',
        'name_taken' => 'That name is already taken.',
        'name' => 'Use 2–20 letters, numbers or _ for your name.',
        'password' => 'Use at least 6 characters for your password.',
        'text' => 'Enter the text on the sign (up to 60 characters).',
        'content' => 'Write what the post is about.',
        'body' => 'Write up to 500 characters.',
        'category' => 'Choose a category.',
        'image' => "This photo can't be uploaded. Try another one.",
        'too_large' => 'The photo is too large.',
        'not_yours' => 'You can only change your own posts.',
        'not_found' => 'This post was deleted.',
        'no_server' => "The community isn't available in this copy of the app.",
        'community_unavailable' => 'Sign in to Claude to use the community here.',
        'read_only' => 'You can read posts here, but you need Contributor access to post, like or comment.',
        'one_account' => 'This Claude account already has a community name. Sign in with it.',
        'quota' => 'The community storage is full.',
        'email' => 'Enter a valid email address.',
        'bad_code' => 'The code is wrong or has expired. Check it, or ask for a new code.',
        'too_many_requests' => 'Too many requests. Wait a minute and try again.',
        'reset_expired' => 'This reset has expired. Ask for a new code.',
        'delete_failed' => "Your account couldn't be deleted. Nothing was changed. Try again.",
        'delete_incomplete' => 'Leaving stopped part-way. Some of your data may already be deleted, and your account is still here. Try again to finish.',
        'email_not_configured' => "Password reset by email isn't set up on this server yet. Use your recovery code instead.",
        _ => 'Something went wrong. Try again.',
      };

  @override
  String toString() => 'CommunityError($code, $status)';
}

/// The community server's API. [base] is its address, e.g.
/// `http://10.0.0.5:8080`; [token] signs requests in.
class CommunityApi {
  CommunityApi(this.base, {this.token, http.Client? client}) : _client = client ?? http.Client();

  final String base;
  final String? token;
  final http.Client _client;

  CommunityApi withToken(String? token) => CommunityApi(base, token: token, client: _client);

  Future<Map<String, dynamic>> _send(String method, String path, [Object? body]) async {
    final req = http.Request(method, Uri.parse('$base$path'));
    req.headers['Content-Type'] = 'application/json';
    if (token != null) req.headers['Authorization'] = 'Bearer $token';
    if (body != null) req.body = jsonEncode(body);
    final http.Response res;
    try {
      res = await http.Response.fromStream(await _client.send(req)).timeout(const Duration(seconds: 30));
    } catch (_) {
      throw const CommunityError('offline');
    }
    Map<String, dynamic> json;
    try {
      json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      // A plain web host answers its own "not found" page: no community
      // server behind this copy of the app (the prototype file, say).
      throw CommunityError(res.statusCode == 404 ? 'no_server' : 'server_error', res.statusCode);
    }
    if (res.statusCode >= 400) throw CommunityError(json['error'] as String? ?? 'server_error', res.statusCode, json['name'] as String?);
    return json;
  }

  Member _member(Map<String, dynamic> j) {
    final u = j['user'] as Map<String, dynamic>;
    return Member(id: u['id'] as int, name: u['name'] as String, token: j['token'] as String);
  }

  /// Creates an account. The recovery code is shown to the user once; it
  /// is the only way back in if the password is forgotten.
  Future<({Member member, String recoveryCode})> signUp(String name, String password) async {
    final j = await _send('POST', '/api/auth/signup', {'name': name, 'password': password});
    return (member: _member(j), recoveryCode: j['recoveryCode'] as String);
  }

  /// The 시·도 (as posts are tagged) and 시·군·구 at a position, named by the
  /// server (Kakao). The position goes in the body and is not stored.
  /// Throws `region_not_configured` where the server has no key.
  Future<({String? region, String? sido, String? district})> regionAt(double lat, double lng) async {
    final j = await _send('POST', '/api/region', {'lat': lat, 'lng': lng});
    return (region: j['region'] as String?, sido: j['sido'] as String?, district: j['district'] as String?);
  }

  /// Forgotten password: sets [password] using the recovery code. Signs in,
  /// ends every other sign-in, and returns the new recovery code (the used
  /// one stops working).
  Future<({Member member, String recoveryCode})> resetPassword(String name, String recoveryCode, String password) async {
    final j = await _send('POST', '/api/auth/reset', {'name': name, 'recoveryCode': recoveryCode, 'password': password});
    return (member: _member(j), recoveryCode: j['recoveryCode'] as String);
  }

  /// A new recovery code for the signed-in member (the old one stops
  /// working); needs the current password.
  Future<String> newRecoveryCode(String password) async =>
      (await _send('POST', '/api/auth/recovery-code', {'password': password}))['recoveryCode'] as String;

  /// The signed-in member's verified email for password resets (null when
  /// none), and whether this server can send email at all.
  Future<({String? email, bool available})> resetEmail() async {
    final j = await _send('GET', '/api/auth/email');
    return (email: j['email'] as String?, available: j['emailAvailable'] == true);
  }

  /// Sends a code to [email] to make it the signed-in member's reset email;
  /// needs the password. Minutes the code lasts.
  Future<int> addResetEmail(String email, String password) async =>
      (await _send('POST', '/api/auth/email', {'email': email, 'password': password}))['minutes'] as int? ?? 15;

  /// Confirms that email with the code sent to it; the email now kept.
  Future<String> verifyResetEmail(String code) async => (await _send('POST', '/api/auth/email/verify', {'code': code}))['email'] as String;

  /// Forgotten password: asks for a code at [email]. The same answer whether
  /// or not an account has it. Minutes the code lasts.
  Future<int> forgotPassword(String email) async =>
      (await _send('POST', '/api/auth/forgot', {'email': email}))['minutes'] as int? ?? 15;

  /// The code from that email: a short, one-time permission to set a new password.
  Future<String> checkResetCode(String email, String code) async =>
      (await _send('POST', '/api/auth/forgot/verify', {'email': email, 'code': code}))['resetToken'] as String;

  /// Sets the new password with that permission. Every sign-in ends; the
  /// member signs in again.
  Future<void> setPasswordWith(String resetToken, String password) =>
      _send('POST', '/api/auth/forgot/reset', {'resetToken': resetToken, 'password': password});

  /// Leaves the community: deletes the signed-in account (with the
  /// password) and what is tied to it. How many posts were deleted, how many
  /// were kept under the left author (others had reacted to them), and how
  /// many photos could not be removed (a copy of the app that may not).
  Future<({int deleted, int kept, int photosLeft})> deleteAccount(String password) async {
    final j = await _send('POST', '/api/account/delete', {'password': password});
    return (deleted: j['postsDeleted'] as int? ?? 0, kept: j['postsKept'] as int? ?? 0, photosLeft: j['photosLeft'] as int? ?? 0);
  }

  Future<Member> logIn(String name, String password) async =>
      _member(await _send('POST', '/api/auth/login', {'name': name, 'password': password}));

  Future<void> logOut() => _send('POST', '/api/auth/logout');

  Future<List<String>> regions() async => [for (final r in (await _send('GET', '/api/regions'))['regions'] as List) r as String];

  Future<List<Post>> posts({PostSort sort = PostSort.latest, String? region, PostCategory? category, bool saved = false, bool mine = false}) async {
    final q = {
      if (sort == PostSort.popular) 'sort': 'popular',
      if (region != null) 'region': region,
      if (category != null) 'category': category.name,
      if (saved) 'saved': '1',
      if (mine) 'mine': '1',
    };
    final query = q.isEmpty ? '' : '?${Uri(queryParameters: q).query}';
    final j = await _send('GET', '/api/posts$query');
    return [for (final p in j['posts'] as List) Post.fromJson(p as Map<String, dynamic>, base)];
  }

  Future<Post> post(int id) async => Post.fromJson((await _send('GET', '/api/posts/$id'))['post'] as Map<String, dynamic>, base);

  /// Shares a photo. [jpeg] must already be stripped of metadata
  /// ([cleanPhoto]); the server strips it again. [body] or [text] (or both)
  /// says what the post is about.
  Future<Post> createPost({
    required Uint8List jpeg,
    required String text,
    required String meaning,
    String? region,
    PostCategory category = PostCategory.free,
    String body = '',
  }) async {
    final j = await _send('POST', '/api/posts', {
      'category': category.name,
      'body': body,
      'text': text,
      'meaning': meaning,
      'region': region,
      'image': base64Encode(jpeg),
    });
    return Post.fromJson(j['post'] as Map<String, dynamic>, base);
  }

  /// Counts one view of the post (it was opened) and returns it.
  Future<Post> viewPost(int id) async => Post.fromJson((await _send('POST', '/api/posts/$id/view'))['post'] as Map<String, dynamic>, base);

  Future<void> deletePost(int id) => _send('DELETE', '/api/posts/$id');

  Future<Post> setLiked(int id, bool liked) async =>
      Post.fromJson((await _send(liked ? 'PUT' : 'DELETE', '/api/posts/$id/like'))['post'] as Map<String, dynamic>, base);

  Future<Post> setSaved(int id, bool saved) async =>
      Post.fromJson((await _send(saved ? 'PUT' : 'DELETE', '/api/posts/$id/save'))['post'] as Map<String, dynamic>, base);

  Future<List<Comment>> comments(int postId) async =>
      [for (final c in (await _send('GET', '/api/posts/$postId/comments'))['comments'] as List) Comment.fromJson(c as Map<String, dynamic>)];

  Future<Comment> addComment(int postId, String body) async =>
      Comment.fromJson((await _send('POST', '/api/posts/$postId/comments', {'body': body}))['comment'] as Map<String, dynamic>);

  Future<void> deleteComment(int id) => _send('DELETE', '/api/comments/$id');
}
