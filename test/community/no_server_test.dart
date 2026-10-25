import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sign_swipe/community/community_api.dart';

/// A copy of the app with no community behind it (the prototype file on a
/// plain web host) says so, instead of "Something went wrong. Try again.",
/// which no retry could fix.
void main() {
  test('a plain "not found" page: no community here', () async {
    final api = CommunityApi('http://test', client: MockClient((_) async => http.Response('Not found', 404)));
    await expectLater(
      api.posts(),
      throwsA(isA<CommunityError>()
          .having((e) => e.code, 'code', 'no_server')
          .having((e) => e.message, 'message', "The community isn't available in this copy of the app.")),
    );
  });

  test('the server failing is still a server error', () async {
    final api = CommunityApi('http://test', client: MockClient((_) async => http.Response('<html>Bad gateway</html>', 502)));
    await expectLater(api.posts(), throwsA(isA<CommunityError>().having((e) => e.code, 'code', 'server_error')));
  });

  test("the page's own community answers like the server", () async {
    // What the Artifact page answers when this Claude account already has
    // a community name.
    final api = CommunityApi('', client: MockClient((_) async => http.Response('{"error":"one_account"}', 409)));
    await expectLater(
      api.signUp('mina', 'secret1'),
      throwsA(isA<CommunityError>().having((e) => e.message, 'message', 'This Claude account already has a community name. Sign in with it.')),
    );
  });
}
