import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/sign_card.dart';
import '../models/sign_photo.dart';

/// A sign the user photographed and saved (FR-OCR-10): the card and, when
/// the photo was kept, the photo with every line found in it.
class MySign {
  const MySign({required this.card, this.photo, required this.created});

  final SignCard card;
  final SignPhoto? photo;
  final DateTime created;

  Map<String, dynamic> toJson() => {
        'card': card.toJson(),
        if (photo != null) 'photo': photo!.toJson(),
        'created': created.toIso8601String(),
      };

  factory MySign.fromJson(Map<String, dynamic> json) {
    final card = SignCard.fromJson(json['card'] as Map<String, dynamic>, MySignsRepository.deckId);
    return MySign(
      card: card,
      photo: json['photo'] == null || card.photo == null
          ? null
          : SignPhoto.fromJson(card.photo!, json['photo'] as Map<String, dynamic>),
      created: DateTime.tryParse(json['created'] as String? ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}

/// My Signs are kept on the device only, as JSON in SharedPreferences;
/// their photos are files in the app's documents folder.
class MySignsRepository {
  MySignsRepository(this._prefs);

  static const deckId = 'my';
  static const _key = 'mySigns.v1';

  final SharedPreferences _prefs;

  List<MySign> load() {
    final raw = _prefs.getString(_key);
    if (raw == null) return const [];
    try {
      return [for (final j in jsonDecode(raw) as List) MySign.fromJson(j as Map<String, dynamic>)];
    } catch (_) {
      return const [];
    }
  }

  Future<void> save(List<MySign> signs) => _prefs.setString(_key, jsonEncode([for (final s in signs) s.toJson()]));
}
