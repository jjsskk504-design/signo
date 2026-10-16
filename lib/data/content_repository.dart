import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/deck.dart';
import '../models/sign_photo.dart';
import '../models/sign_scene.dart';

/// Loads the official decks. In M1 they ship as a bundled JSON asset;
/// M3 replaces this with Firestore sync plus a local cache (FR-DECK-04).
class ContentRepository {
  ContentRepository({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  static const assetPath = 'assets/content/decks.json';
  static const photosPath = 'assets/content/photos.json';
  static const wordsPath = 'assets/content/words.json';
  static const scenesPath = 'assets/content/scenes.json';

  final AssetBundle _bundle;

  Future<List<Deck>> loadDecks() async {
    final raw = await _bundle.loadString(assetPath);
    return parseDecks(raw);
  }

  /// Real sign photos with credits and readable areas, by key.
  Future<Map<String, SignPhoto>> loadPhotos() async => parsePhotos(await _bundle.loadString(photosPath));

  /// Everyday sign words with meanings per app language.
  Future<Map<String, Map<String, String>>> loadWords() async => parseWords(await _bundle.loadString(wordsPath));

  /// Card id → its scene (assets/content/scenes.json).
  Future<Map<String, SignScene>> loadScenes() async => parseScenes(await _bundle.loadString(scenesPath));

  static Map<String, SignScene> parseScenes(String raw) {
    final scenes = (jsonDecode(raw) as Map<String, dynamic>)['scenes'] as Map<String, dynamic>;
    return {for (final e in scenes.entries) e.key: SignScene.fromJson(e.value as Map<String, dynamic>)};
  }

  /// The woman alone, for cards without a scene (scenes.json "companion").
  Future<SceneCompanion?> loadCompanion() async => parseCompanion(await _bundle.loadString(scenesPath));

  static SceneCompanion? parseCompanion(String raw) {
    final json = (jsonDecode(raw) as Map<String, dynamic>)['companion'] as Map<String, dynamic>?;
    return json == null ? null : SceneCompanion.fromJson(json);
  }

  static Map<String, Map<String, String>> parseWords(String raw) {
    final words = (jsonDecode(raw) as Map<String, dynamic>)['words'] as Map<String, dynamic>;
    return {for (final e in words.entries) e.key: Map<String, String>.from(e.value as Map)};
  }

  static Map<String, SignPhoto> parsePhotos(String raw) {
    final photos = (jsonDecode(raw) as Map<String, dynamic>)['photos'] as Map<String, dynamic>;
    return {for (final e in photos.entries) e.key: SignPhoto.fromJson(e.key, e.value as Map<String, dynamic>)};
  }

  static List<Deck> parseDecks(String raw) {
    final json = jsonDecode(raw) as Map<String, dynamic>;
    return (json['decks'] as List)
        .map((d) => Deck.fromJson(d as Map<String, dynamic>))
        .toList();
  }
}
