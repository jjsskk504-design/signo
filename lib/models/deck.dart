import 'sign_card.dart';

class Deck {
  const Deck({
    required this.id,
    required this.title,
    required this.category,
    required this.level,
    required this.icon,
    required this.cards,
  });

  final String id;
  final Map<String, String> title;
  final String category;
  final int level;

  /// A single emoji shown on the deck tile.
  final String icon;
  final List<SignCard> cards;

  factory Deck.fromJson(Map<String, dynamic> json) {
    final id = json['id'] as String;
    return Deck(
      id: id,
      title: Map<String, String>.from(json['title'] as Map),
      category: json['category'] as String,
      level: json['level'] as int? ?? 1,
      icon: json['icon'] as String? ?? '🪧',
      cards: (json['cards'] as List)
          .map((c) => SignCard.fromJson(c as Map<String, dynamic>, id))
          .toList(),
    );
  }
}
