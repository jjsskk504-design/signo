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

  test('no generated scenes: every card shows its real sign photo', () {
    expect(scenes, isEmpty, reason: 'scene pictures were generated, with made-up signs');
  });

  test('a scene, if one is added, belongs to a card and its picture is there at the stated size', () {
    for (final e in scenes.entries) {
      expect(cardIds, contains(e.key), reason: 'no card ${e.key}');
      final file = File(e.value.asset);
      expect(file.existsSync(), isTrue, reason: e.value.asset);
      final picture = img.decodeImage(file.readAsBytesSync())!;
      expect([picture.width, picture.height], [e.value.width, e.value.height], reason: e.value.asset);
    }
  });

  test('the woman for cards without a scene is there at the stated size, and leaves the sign room', () {
    final companion = ContentRepository.parseCompanion(File(ContentRepository.scenesPath).readAsStringSync());
    expect(companion, isNotNull);
    final picture = img.decodeImage(File(companion!.asset).readAsBytesSync())!;
    expect([picture.width, picture.height], [companion.width, companion.height]);
    expect(picture.numChannels, 4, reason: 'cut out, so it needs transparency');
    expect(companion.heightShare, inExclusiveRange(.3, 1));
    expect(companion.photoLeft, inExclusiveRange(0, .4), reason: 'most of the card stays for the sign');
    final m = companion.mark!;
    // Near her head: above or at her picture's top, toward the sign.
    expect(m.x, inInclusiveRange(.5, 1.1));
    expect(m.y, inInclusiveRange(-.2, .3));
    expect(m.size, inExclusiveRange(0, .5));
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
