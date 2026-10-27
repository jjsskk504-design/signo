import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

/// Every study card's photo loads, is listed with its real size, shows the
/// card's own sign, and no picture is bundled twice.
void main() {
  final photos = (jsonDecode(File('assets/content/photos.json').readAsStringSync()) as Map)['photos'] as Map<String, dynamic>;
  final decks = (jsonDecode(File('assets/content/decks.json').readAsStringSync()) as Map)['decks'] as List;
  final cards = [for (final d in decks) ...((d as Map)['cards'] as List).cast<Map<String, dynamic>>()];
  String plain(String s) => s.replaceAll(RegExp(r'\s'), '');

  test('each photo file exists, decodes, and has the size photos.json gives', () {
    for (final MapEntry(:key, :value) in photos.entries) {
      final file = File(value['asset'] as String);
      expect(file.existsSync(), isTrue, reason: '$key: ${file.path} missing');
      final image = img.decodeImage(file.readAsBytesSync());
      expect(image, isNotNull, reason: '$key does not decode');
      expect([image!.width, image.height], [value['width'], value['height']], reason: key);
      for (final area in value['areas'] as List) {
        final b = ((area as Map)['box'] as List).map((v) => (v as num).toDouble()).toList();
        expect(b[0] >= 0 && b[1] >= 0 && b[2] > 0 && b[3] > 0 && b[0] + b[2] <= 1.01 && b[1] + b[3] <= 1.01, isTrue, reason: '$key box $b');
      }
    }
  });

  test('no picture is bundled twice under different names', () {
    final seen = <String, String>{};
    for (final f in Directory('assets/photos').listSync(recursive: true).whereType<File>()) {
      final id = base64.encode(f.readAsBytesSync());
      expect(seen[id], isNull, reason: '${f.path} is the same picture as ${seen[id]}');
      seen[id] = f.path;
    }
  });

  test('only real sign photos: no generated card pictures or scenes are bundled or listed', () {
    expect(Directory('assets/cards').existsSync(), isFalse, reason: 'the generated card pictures');
    final scenes = Directory('assets/scenes').listSync().whereType<File>().map((f) => f.uri.pathSegments.last);
    expect(scenes, ['companion.png'], reason: 'no generated scenes, only the character drawn beside a real photo');
    for (final MapEntry(:key, :value) in photos.entries) {
      expect(value['asset'], startsWith('assets/photos/'), reason: key);
    }
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec.contains('assets/cards/'), isFalse);
  });

  test('every card links to a photo that shows its own sign text', () {
    for (final card in cards) {
      final photo = photos[card['photo']] as Map?;
      expect(photo, isNotNull, reason: '${card['id']} has no photo');
      final sign = plain(card['textKo'] as String);
      final texts = [for (final a in photo!['areas'] as List) if ((a as Map)['text'] != null) plain(a['text'] as String)];
      expect(texts.any((t) => t.contains(sign) || (t.length > 1 && sign.contains(t))), isTrue, reason: '${card['id']}: no area reads ${card['textKo']}');
    }
  });

  test('every photo is a real one from Wikimedia Commons, with a full credit and a free licence', () {
    final free = RegExp(r'^(CC0|CC BY(-SA)? [\d.]+( kr)?|Public domain)$');
    for (final MapEntry(:key, :value) in photos.entries) {
      final credit = value['credit'] as Map?;
      for (final field in ['title', 'artist', 'license', 'page', if (credit?['license'] != 'Public domain') 'licenseUrl']) {
        expect((credit?[field] as String?)?.isNotEmpty, isTrue, reason: '$key credit.$field');
      }
      expect(credit!['page'], startsWith('https://commons.wikimedia.org/wiki/File:'), reason: key);
      expect(free.hasMatch(credit['license'] as String), isTrue, reason: '$key: ${credit['license']}');
    }
  });
}
