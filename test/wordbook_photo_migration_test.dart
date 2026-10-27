import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sign_swipe/data/content_repository.dart';
import 'package:sign_swipe/state/providers.dart';
import 'package:sign_swipe/state/wordbook.dart';

/// Words saved before the photos were replaced keep a copy of the old
/// picture's path. Once the app's photos load, each follows its photo:
/// a replaced one shows the new picture with the word's area on it, a
/// removed one shows none, the user's own photo stays, and the words and
/// their review record are kept.
void main() {
  test('saved words follow replaced and removed photos, and keep their record', () async {
    final saved = [
      // 우체국: its generated picture was replaced by a real photo.
      {
        'id': 'card:svc-ucheguk', 'text': '우체국', 'meaning': 'Post office', 'savedAt': '2026-10-20T10:00:00.000',
        'cardId': 'svc-ucheguk', 'right': 2, 'wrong': 1, 'streak': 2,
        'photo': {'key': 'svc-ucheguk', 'asset': 'assets/cards/services/svc-ucheguk.jpg', 'width': 378, 'height': 258},
        'box': [.5, .1, .3, .3],
      },
      // 세탁소: no real photo, so the card and its picture are gone.
      {
        'id': 'card:svc-setakso', 'text': '세탁소', 'meaning': 'Laundry', 'savedAt': '2026-10-21T10:00:00.000',
        'cardId': 'svc-setakso', 'right': 1, 'wrong': 0, 'streak': 1,
        'photo': {'key': 'svc-setakso', 'asset': 'assets/cards/services/svc-setakso.jpg', 'width': 378, 'height': 258},
        'box': [.2, .2, .4, .2],
      },
      // A photo the user took stays as it is.
      {
        'id': 'photo:mine:빵', 'text': '빵', 'meaning': 'Bread', 'savedAt': '2026-10-22T10:00:00.000', 'right': 0, 'wrong': 0, 'streak': 0,
        'photo': {'key': 'mine', 'file': '/photos/mine.jpg', 'width': 100, 'height': 100},
      },
    ];
    SharedPreferences.setMockInitialValues({'wordbook.v1': jsonEncode(saved)});
    final prefs = await SharedPreferences.getInstance();
    final photos = ContentRepository.parsePhotos(File(ContentRepository.photosPath).readAsStringSync());
    final c = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      photosProvider.overrideWith((ref) async => photos),
    ]);
    addTearDown(c.dispose);
    c.listen(wordbookProvider, (a, b) {});
    await c.read(photosProvider.future);
    await Future<void>.delayed(Duration.zero);

    final words = {for (final e in c.read(wordbookProvider)) e.id: e};
    expect(words.keys, ['card:svc-ucheguk', 'card:svc-setakso', 'photo:mine:빵'], reason: 'every word kept');

    final post = words['card:svc-ucheguk']!;
    expect(post.photo!.asset, photos['svc-ucheguk']!.asset);
    expect(post.photo!.asset, startsWith('assets/photos/'));
    expect(post.box, photos['svc-ucheguk']!.areas.firstWhere((a) => a.text == '우체국').box, reason: 'the word on the new photo');
    expect((post.right, post.wrong, post.streak), (2, 1, 2), reason: 'the review record stays');

    final laundry = words['card:svc-setakso']!;
    expect(laundry.photo, isNull, reason: 'no old picture left to show');
    expect(laundry.box, isNull);
    expect(laundry.text, '세탁소');

    expect(words['photo:mine:빵']!.photo!.file, '/photos/mine.jpg');

    // Kept that way: what is stored no longer names the old pictures.
    final stored = prefs.getString('wordbook.v1')!;
    expect(stored.contains('assets/cards/'), isFalse);
  });
}
