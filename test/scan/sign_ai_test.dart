import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/l10n/strings.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:sign_swipe/scan/photo_explorer.dart';
import 'package:sign_swipe/scan/quality/frame_analyzer.dart';
import 'package:sign_swipe/scan/region.dart';
import 'package:sign_swipe/scan/sign_ai.dart';
import 'package:sign_swipe/scan/sign_reader.dart';

/// The app's side of the sign analysis: the request to the server, what
/// each answer becomes, the checks before anything is sent, and the
/// messages: a photo problem, nothing readable, or a failure to retry.
void main() {
  // A real sign photo from the app: "금연" (No smoking) at .44, .39.
  final sign = File('assets/cards/notices/notice-geumyeon.jpg').readAsBytesSync();
  const signBox = NRect(.42, .37, .43, .31);

  final ok = {
    'status': 'ok', 'text': '금연', 'reading': 'geumyeon', 'meaning': 'No smoking', 'signType': '경고',
    'explanation': '담배를 피우면 안 된다는 뜻이에요.', 'quiz': {'text': '금연', 'answer': 'No smoking', 'choices': ['Exit', 'No smoking', 'Open']},
  };

  group('the client', () {
    test('sends the selection as a JPEG with the languages, and reads the answer', () async {
      late Map<String, dynamic> sent;
      late Uri to;
      final ai = SignAi('http://server', client: MockClient((req) async {
        to = req.url;
        sent = jsonDecode(req.body) as Map<String, dynamic>;
        return http.Response(jsonEncode(ok), 200, headers: {'content-type': 'application/json; charset=utf-8'});
      }));
      final r = await ai.analyze(Uint8List.fromList([0xff, 0xd8, 1, 2, 3]), 'en', explainIn: 'ko');
      expect(to.toString(), 'http://server/api/analyze-sign');
      expect(base64Decode(sent['image'] as String), [0xff, 0xd8, 1, 2, 3]);
      expect((sent['lang'], sent['explainLang']), ('en', 'ko'));
      expect(r.ok, isTrue);
      expect((r.text, r.meaning, r.answer), ('금연', 'No smoking', 'No smoking'));
      expect(r.choices, contains(r.answer));
    });

    test('each failure, by code', () async {
      Future<String> codeFor(Future<http.Response> Function() reply) async {
        try {
          await SignAi('http://server', client: MockClient((_) => reply()), timeout: const Duration(milliseconds: 200))
              .analyze(Uint8List(4), 'en');
          return 'none';
        } on SignAiError catch (e) {
          return e.code;
        }
      }

      http.Response json(int status, Object body) => http.Response(jsonEncode(body), status);
      expect(await codeFor(() async => json(503, {'error': 'ai_not_configured'})), 'unavailable', reason: 'no key on the server');
      expect(await codeFor(() async => http.Response('<html>Not found</html>', 404)), 'unavailable', reason: 'no API at all');
      expect(await codeFor(() async => json(429, {'error': 'ai_rate_limited'})), 'rate_limited');
      expect(await codeFor(() async => json(503, {'error': 'ai_busy'})), 'busy', reason: 'busy is not "no analysis here"');
      expect(await codeFor(() async => json(504, {'error': 'ai_timeout'})), 'timeout');
      expect(await codeFor(() async => json(502, {'error': 'ai_failed'})), 'failed');
      // Held back or cut off by Gemini: the plain failure, to try again.
      expect(await codeFor(() async => json(502, {'error': 'ai_blocked'})), 'failed');
      expect(await codeFor(() async => json(502, {'error': 'ai_incomplete'})), 'failed');
      expect(await codeFor(() async => json(502, {'error': 'ai_malformed'})), 'failed', reason: 'a reading given wrongly');
      expect(await codeFor(() => throw const SocketException('no route')), 'offline');
      expect(await codeFor(() => Future.delayed(const Duration(seconds: 2), () => json(200, ok))), 'timeout', reason: 'the app gives up too');
    });
  });

  test('each failure is told in plain words (Korean shown)', () {
    String ko(String code) => tr('ko', SignAiError(code).message);
    expect(ko('busy'), 'AI 서버가 혼잡해요. 잠시 후 다시 시도해 주세요.');
    expect(ko('rate_limited'), 'AI 사용량이 많아요. 잠시 후 다시 시도해 주세요.');
    expect(ko('timeout'), '분석 시간이 초과됐어요. 다시 시도해 주세요.');
    expect(ko('failed'), '사진을 분석하지 못했어요. 다시 시도해 주세요.');
  });

  test('the same picture is sent once; a failure, or a different picture, is sent again', () async {
    var requests = 0;
    var fail = false;
    final ai = SignAi('http://server', client: MockClient((_) async {
      requests++;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      if (fail) return http.Response(jsonEncode({'error': 'ai_busy'}), 503, headers: {'content-type': 'application/json'});
      return http.Response(jsonEncode({...ok, 'model': 'quick-model', 'timing': {'serverMs': 2100, 'geminiMs': 2000}}), 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }));
    final picture = Uint8List.fromList(List.generate(500, (i) => i % 256));
    // Two at once (a double tap): one request.
    final both = await Future.wait([ai.analyze(picture, 'en'), ai.analyze(picture, 'en')]);
    expect(requests, 1);
    expect(both[1].text, both[0].text);
    expect([both[0].model, both[0].serverMs, both[0].geminiMs], ['quick-model', 2100, 2000]);
    // Again later: the reading kept.
    await ai.analyze(picture, 'en');
    expect(requests, 1);
    // Another language, or another picture: asked.
    await ai.analyze(picture, 'ja');
    await ai.analyze(Uint8List.fromList(List.generate(500, (i) => (i + 1) % 256)), 'en');
    expect(requests, 3);
    // A failure isn't kept: trying again asks again.
    fail = true;
    final other = Uint8List.fromList(List.generate(400, (i) => 7));
    await expectLater(ai.analyze(other, 'en'), throwsA(isA<SignAiError>()));
    fail = false;
    await ai.analyze(other, 'en');
    expect(requests, 5);
  });

  group('reading a selected area', () {
    late int requests;
    SignAi answering(Object body, [int status = 200]) => SignAi('http://server', client: MockClient((_) async {
          requests++;
          return http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json; charset=utf-8'});
        }));
    setUp(() => requests = 0);

    Future<Object?> read(Uint8List photo, NRect box, SignAi? ai) async {
      try {
        return await readSelectedArea(photo: () async => photo, box: box, ai: ai, lang: 'en', explainIn: 'ko');
      } on RegionMessage catch (m) {
        return m;
      }
    }

    test('a clear sign: the reading', () async {
      final r = await read(sign, signBox, answering(ok)) as SignReading;
      expect(r.text, '금연');
      expect(requests, 1);
    });

    test('a blurry, tiny or dark area is a photo problem, said before anything is sent', () async {
      final photo = img.decodeImage(sign)!;
      final blurred = Uint8List.fromList(img.encodeJpg(img.gaussianBlur(photo.clone(), radius: 4)));
      final dark = Uint8List.fromList(img.encodeJpg(img.adjustColor(photo.clone(), brightness: .12)));
      final cases = [
        (blurred, signBox, blurryMessage),
        (sign, const NRect(.5, .5, .03, .03), tooSmallMessage),
        (dark, signBox, 'The photo is too dark to read the letters accurately.'),
      ];
      for (final (bytes, box, key) in cases) {
        final m = await read(bytes, box, answering(ok)) as RegionMessage;
        expect(m.key, key);
        expect(m.trouble, RegionTrouble.quality);
      }
      expect(requests, 0, reason: 'nothing was sent');
    });

    test("what the reader says it can't read is said as such, never guessed", () async {
      for (final (status, key, trouble) in [
        ('blurry', blurryMessage, RegionTrouble.quality),
        ('too_small', tooSmallMessage, RegionTrouble.quality),
        ('not_a_sign', 'No sign was found in the selected area. Take the photo again so the sign shows clearly.', RegionTrouble.unreadable),
        ('no_text', "The text in the selected area couldn't be read for sure. Select the letters again.", RegionTrouble.unreadable),
      ]) {
        final m = await read(sign, signBox, answering({'status': status})) as RegionMessage;
        expect((m.key, m.trouble), (key, trouble), reason: status);
      }
    });

    test('failures can be tried again; no analysis here means the app reads it its own way', () async {
      final m = await read(sign, signBox, answering({'error': 'ai_rate_limited'}, 429)) as RegionMessage;
      expect(m.trouble, RegionTrouble.failed);
      expect(m.key, 'AI usage is high right now. Try again in a moment.');
      final busy = await read(sign, signBox, answering({'error': 'ai_busy'}, 503)) as RegionMessage;
      expect((busy.key, busy.trouble), ('The AI server is busy. Try again in a moment.', RegionTrouble.failed));
      expect(await read(sign, signBox, answering({'error': 'ai_not_configured'}, 503)), isNull);
      expect(await read(sign, signBox, null), isNull);
    });

    test('what is sent is the area dragged out with a margin, so no letter at its edge is cut', () async {
      late Uint8List sent;
      final ai = SignAi('http://server', client: MockClient((req) async {
        sent = base64Decode((jsonDecode(req.body) as Map)['image'] as String);
        return http.Response(jsonEncode(ok), 200, headers: {'content-type': 'application/json; charset=utf-8'});
      }));
      await read(sign, signBox, ai);
      final whole = img.decodeImage(sign)!;
      final part = img.decodeJpg(sent)!;
      final px = pixelRect(withMargin(signBox), Size(whole.width.toDouble(), whole.height.toDouble()));
      expect((part.width, part.height), (px.width.toInt(), px.height.toInt()), reason: 'the box and its margin, not resized (under 768)');
      final inner = pixelRect(signBox, Size(whole.width.toDouble(), whole.height.toDouble()));
      expect(part.width, greaterThan(inner.width.toInt()), reason: 'a margin around it');
      // The same picture: the middle of the part is the middle of the box.
      final a = part.getPixel(part.width ~/ 2, part.height ~/ 2);
      final b = whole.getPixel((px.left + px.width / 2).toInt(), (px.top + px.height / 2).toInt());
      expect((a.r - b.r).abs() + (a.g - b.g).abs() + (a.b - b.b).abs(), lessThan(40));
    });
  });
}

