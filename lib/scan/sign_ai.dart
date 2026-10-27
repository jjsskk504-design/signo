import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../community/community_state.dart' show communityServerProvider;

/// What the server's sign analysis (Gemini) read in a selected area.
class SignReading {
  const SignReading({
    required this.status,
    this.text = '',
    this.reading = '',
    this.meaning = '',
    this.signType = '',
    this.explanation = '',
    this.choices = const [],
    this.answer = '',
    this.name = '',
    this.hangul = '',
    this.knownPlace = false,
    this.placeType = '',
    this.offerings = const [],
  });

  /// "ok", or why there is no reading: "blurry", "too_small", "no_text",
  /// "not_a_sign".
  final String status;

  /// The text on the sign, as read; empty unless [ok].
  final String text;

  /// Its romanization.
  final String reading;
  final String meaning;

  /// The kind of sign (a shop name, a warning…).
  final String signType;

  /// What a learner needs to know about it.
  final String explanation;

  /// The quiz: what [text] means, from [choices]; [answer] is the meaning
  /// read, never a guess.
  final List<String> choices;
  final String answer;

  /// The shop or brand name the sign shows; empty for a sign naming none.
  final String name;

  /// How a sign not in Hangul (an English brand name) is written and said
  /// in Korean; empty for Hangul text or when Gemini wasn't sure.
  final String hangul;

  /// Whether Gemini knows this very brand or shop for certain; when not,
  /// what it is and what it sells are left to check.
  final bool knownPlace;

  /// What kind of shop or brand it is; empty when not known.
  final String placeType;

  /// Its main products or services, only for a place known for certain.
  final List<String> offerings;

  bool get ok => status == 'ok';

  factory SignReading.fromJson(Map<String, dynamic> j) {
    final quiz = j['quiz'] as Map<String, dynamic>?;
    return SignReading(
      status: j['status'] as String? ?? 'no_text',
      text: j['text'] as String? ?? '',
      reading: j['reading'] as String? ?? '',
      meaning: j['meaning'] as String? ?? '',
      signType: j['signType'] as String? ?? '',
      explanation: j['explanation'] as String? ?? '',
      choices: [for (final c in (quiz?['choices'] as List? ?? const [])) '$c'],
      answer: quiz?['answer'] as String? ?? '',
      name: j['name'] as String? ?? '',
      hangul: j['hangul'] as String? ?? '',
      knownPlace: j['knownPlace'] == true,
      placeType: j['placeType'] as String? ?? '',
      offerings: [for (final o in (j['offerings'] as List? ?? const [])) '$o'],
    );
  }
}

/// Why the analysis could not be done.
class SignAiError implements Exception {
  const SignAiError(this.code);

  /// "unavailable" (no server, or no Gemini key on it), "key_refused" (a
  /// key is set but Gemini refuses it), "offline", "timeout", "busy"
  /// (Gemini overloaded for now), "rate_limited" or "failed".
  final String code;

  /// The app should read the area its own way instead.
  bool get unavailable => code == 'unavailable';

  /// What to tell the learner, as an l10n key.
  String get message => switch (code) {
        'offline' => "Couldn't reach the analysis server. Check your connection and try again.",
        'timeout' => 'The analysis took too long. Try again.',
        'busy' => 'The AI server is busy. Try again in a moment.',
        'rate_limited' => 'AI usage is high right now. Try again in a moment.',
        'key_refused' => "The analysis server's Gemini key was refused. Check the key set on the server.",
        _ => "Couldn't analyze the photo. Try again.",
      };

  @override
  String toString() => 'SignAiError($code)';
}

/// Sends a selected area to the server, which reads it with Gemini. The
/// Gemini key stays on the server.
class SignAi {
  /// [timeout] outlasts the server's own wait for Gemini (90 s), so its
  /// answer, or its timeout, is what the learner sees.
  SignAi(this.base, {http.Client? client, this.timeout = const Duration(seconds: 100)}) : _client = client ?? http.Client();

  final String base;
  final http.Client _client;
  final Duration timeout;

  /// Reads [jpeg] (the selected area): the meaning in [lang], the notes
  /// (the kind of sign, what to know) in [explainIn].
  Future<SignReading> analyze(Uint8List jpeg, String lang, {String? explainIn}) async {
    final http.Response res;
    try {
      res = await _client
          .post(
            Uri.parse('$base/api/analyze-sign'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'image': base64Encode(jpeg), 'lang': lang, 'explainLang': explainIn ?? lang}),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const SignAiError('timeout');
    } catch (_) {
      throw const SignAiError('offline');
    }
    Map<String, dynamic>? json;
    try {
      json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      json = null;
    }
    if (res.statusCode == 200 && json != null) return SignReading.fromJson(json);
    final error = json?['error'] as String?;
    // A plain web host (no API behind it) or a server without a Gemini key.
    if (res.statusCode == 404 || error == 'ai_not_configured' || json == null) throw const SignAiError('unavailable');
    throw SignAiError(switch (error) {
      'ai_rate_limited' => 'rate_limited',
      'ai_busy' => 'busy',
      'ai_key_refused' => 'key_refused',
      'ai_timeout' => 'timeout',
      _ => 'failed',
    });
  }
}

/// The analysis, on the app's server; null where there is none (a copy of
/// the app without a server, such as an Artifact page).
final signAiProvider = Provider<SignAi?>((ref) {
  final base = ref.watch(communityServerProvider);
  if (base == null || base.isEmpty) return null;
  return SignAi(base);
});
