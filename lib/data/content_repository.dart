import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/deck.dart';

/// Loads the official decks. In M1 they ship as a bundled JSON asset;
/// M3 replaces this with Firestore sync plus a local cache (FR-DECK-04).
class ContentRepository {
  ContentRepository({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  static const assetPath = 'assets/content/decks.json';

  final AssetBundle _bundle;

  Future<List<Deck>> loadDecks() async {
    final raw = await _bundle.loadString(assetPath);
    return parseDecks(raw);
  }

  static List<Deck> parseDecks(String raw) {
    final json = jsonDecode(raw) as Map<String, dynamic>;
    return (json['decks'] as List)
        .map((d) => Deck.fromJson(d as Map<String, dynamic>))
        .toList();
  }
}
