import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/data/content_repository.dart';
import 'package:sign_swipe/models/sign_card.dart';
import 'package:sign_swipe/ui/widgets/card_faces.dart';
import 'package:sign_swipe/ui/widgets/photo_fill.dart';

void main() {
  final photos = ContentRepository.parsePhotos(File(ContentRepository.photosPath).readAsStringSync());
  final cards = {
    for (final d in ContentRepository.parseDecks(File(ContentRepository.assetPath).readAsStringSync()))
      for (final c in d.cards) c.id: c,
  };

  test('the study screen keeps the card\'s own sign in view, not every text on the photo', () {
    // 지하철: 지하철입구 on both pillars of the entrance, and shop signs it may crop.
    final card = cards['transit-jihacheol']!;
    final photo = photos[card.photo]!;
    final kept = signAreas(card, photo);
    expect(kept, hasLength(2));
    expect(photo.areas.where((a) => a.text == '지하철입구').map((a) => a.box), kept);
  });

  test('a crop keeps all the text when it can, else the sign\'s own, else its largest', () {
    final card = cards['transit-jihacheol']!;
    final photo = photos[card.photo]!;
    final focus = signFocus(card, photo);
    expect(focus, hasLength(3));
    expect(focus[0], hasLength(photo.areas.length));
    expect(focus[1], signAreas(card, photo));
    expect(focus[2], hasLength(1));
    expect(focus[2].single.area, signAreas(card, photo).map((b) => b.area).reduce((a, b) => a > b ? a : b));
  });

  test('a photo with no area naming the sign keeps all its areas', () {
    final photo = photos[cards['transit-jihacheol']!.photo]!;
    const card = SignCard(id: 'x', deckId: 'd', textKo: '없는말', romanization: 'eomneunmal', meaning: {'en': 'x'});
    expect(signAreas(card, photo), hasLength(photo.areas.length));
  });

  test('on a phone screen a tall sign photo grows to nearly fill it with its sign whole', () {
    // 금연: the 금연건물 sign, a portrait photo.
    final card = cards['notice-geumyeon']!;
    final photo = photos[card.photo]!;
    const screen = Size(390, 844);
    final rect = PhotoFill.place(photo, screen, fill: true, minShown: CardFront.minShown, keep: signFocus(card, photo));
    expect(rect.height, greaterThan(screen.height * .8));
    final sign = signAreas(card, photo).single;
    expect(rect.left + sign.left * rect.width, greaterThanOrEqualTo(0));
    expect(rect.left + sign.right * rect.width, lessThanOrEqualTo(screen.width));
  });
}
