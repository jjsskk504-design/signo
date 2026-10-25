import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:http/http.dart' as http;

/// The community kept by the page itself: the Artifact build has no server,
/// so its page answers the community server's API in the browser
/// (`window.signoCommunity`, see tool/artifact_community.js). Null on a page
/// served by the community server, which answers the API itself.
http.Client? pageCommunityClient() => globalContext.has('signoCommunity') ? _PageClient() : null;

@JS('signoCommunity.request')
external JSPromise<_Answer> _request(String method, String url, String auth, String body);

extension type _Answer._(JSObject _) implements JSObject {
  external int get status;
  external String get body;
}

/// Hands each request to the page and its answer back, as if from a server.
class _PageClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final body = request is http.Request ? request.body : '';
    final answer = await _request(request.method, request.url.toString(), request.headers['Authorization'] ?? '', body).toDart;
    return http.StreamedResponse(
      Stream.value(utf8.encode(answer.body)),
      answer.status,
      request: request,
      headers: const {'content-type': 'application/json'},
    );
  }
}
