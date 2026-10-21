import 'package:flutter/widgets.dart';

/// How far the photo of the card on top is zoomed and moved, handed down
/// from the swipe deck to the card's photo.
class CardZoom extends InheritedWidget {
  const CardZoom({super.key, required this.scale, required this.offset, required super.child});

  /// 1 is the photo as it fits the card.
  final double scale;

  /// How far the zoomed photo is moved from the middle.
  final Offset offset;

  static CardZoom? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<CardZoom>();

  @override
  bool updateShouldNotify(CardZoom old) => old.scale != scale || old.offset != offset;
}

/// The card's photo, zoomed and moved as the deck's [CardZoom] says, inside
/// the card's own bounds. The buttons and text over the photo stay put.
class CardZoomed extends StatelessWidget {
  const CardZoomed({super.key, required this.child});

  final Widget child;

  static const transformKey = ValueKey('card-zoom');

  @override
  Widget build(BuildContext context) {
    final zoom = CardZoom.of(context);
    final scale = zoom?.scale ?? 1;
    final offset = zoom?.offset ?? Offset.zero;
    return ClipRect(
      child: Transform(
        key: transformKey,
        alignment: Alignment.center,
        transform: Matrix4.identity()
          ..translateByDouble(offset.dx, offset.dy, 0, 1)
          ..scaleByDouble(scale, scale, 1, 1),
        child: child,
      ),
    );
  }
}
