import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:sign_swipe/data/content_repository.dart';

void main() {
  final scenes = ContentRepository.parseScenes(File(ContentRepository.scenesPath).readAsStringSync());
  final cardIds = {
    for (final d in ContentRepository.parseDecks(File(ContentRepository.assetPath).readAsStringSync()))
      for (final c in d.cards) c.id,
  };

  test('every scene belongs to a card and its picture is there at the stated size', () {
    expect(scenes, isNotEmpty);
    for (final e in scenes.entries) {
      expect(cardIds, contains(e.key), reason: 'no card ${e.key}');
      final file = File(e.value.asset);
      expect(file.existsSync(), isTrue, reason: e.value.asset);
      final picture = img.decodeImage(file.readAsBytesSync())!;
      expect([picture.width, picture.height], [e.value.width, e.value.height], reason: e.value.asset);
    }
  });

  test('every question mark sits inside its picture', () {
    for (final e in scenes.entries) {
      final m = e.value.mark;
      expect(m, isNotNull, reason: e.key);
      expect(m!.x, inInclusiveRange(0, 1), reason: e.key);
      expect(m.y, inInclusiveRange(0, 1), reason: e.key);
      expect(m.size, inExclusiveRange(0, .5), reason: e.key);
    }
  });
}
