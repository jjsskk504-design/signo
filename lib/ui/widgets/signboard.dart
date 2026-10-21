import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/strings.dart';
import '../../models/sign_card.dart';
import '../../state/providers.dart';
import 'photo_image.dart';

/// Front-of-card image: the real sign photo when the card has one, shown
/// whole and never cropped (UI spec §2.5), otherwise a styled signboard drawn
/// from the card's text and [SignStyle].
class Signboard extends ConsumerWidget {
  const Signboard({super.key, required this.card, this.compact = false});

  final SignCard card;

  /// Smaller padding and text for thumbnails on the card back.
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = card.photo;
    final photo = key == null ? null : ref.watch(photoProvider(key));
    final asset = card.imageAsset;
    if (photo != null || asset != null) {
      return ColoredBox(
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        child: Padding(
          padding: EdgeInsets.all(compact ? 4 : 10),
          child: photo != null
              ? PhotoImage(photo, semanticLabel: context.t('Korean sign photo'))
              : Image.asset(asset!, fit: BoxFit.contain, semanticLabel: context.t('Korean sign photo')),
        ),
      );
    }
    if (key != null && ref.watch(photosProvider).isLoading) {
      return ColoredBox(color: Theme.of(context).colorScheme.surfaceContainerHigh);
    }
    final look = _SignLook.of(card);
    return Semantics(
      label: 'Korean sign',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(gradient: look.scene),
        // Thumbnails show just the panel, filling the box, so the text stays
        // readable at list size.
        child: compact
            ? Padding(padding: const EdgeInsets.all(4), child: _Panel(card: card, look: look, compact: true))
            : Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: _Panel(card: card, look: look, compact: false),
                ),
              ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.card, required this.look, required this.compact});

  final SignCard card;
  final _SignLook look;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final text = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        card.textKo,
        maxLines: 1,
        style: TextStyle(
          fontSize: compact ? 28 : 64,
          fontWeight: FontWeight.w900,
          color: look.foreground,
          letterSpacing: compact ? 1 : 4,
          shadows: look.glow
              ? [Shadow(color: look.foreground.withValues(alpha: 0.6), blurRadius: compact ? 6 : 16)]
              : null,
        ),
      ),
    );

    return Container(
      constraints: compact ? const BoxConstraints.expand() : const BoxConstraints(minHeight: 120),
      alignment: Alignment.center,
      padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 28, vertical: compact ? 4 : 20),
      decoration: BoxDecoration(
        color: look.panel,
        borderRadius: BorderRadius.circular(look.radius * (compact ? 0.5 : 1)),
        border: look.border == null ? null : Border.all(color: look.border!, width: compact ? 2 : 5),
        boxShadow: compact ? null : const [BoxShadow(color: Color(0x66000000), blurRadius: 18, offset: Offset(0, 8))],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (look.accent != null && !compact) ...[
            Container(
              width: compact ? 6 : 12,
              height: compact ? 28 : 64,
              decoration: BoxDecoration(color: look.accent, borderRadius: BorderRadius.circular(3)),
            ),
            SizedBox(width: compact ? 8 : 16),
          ],
          if (look.icon != null && !compact) ...[
            Icon(look.icon, color: look.iconColor ?? look.foreground, size: compact ? 24 : 52),
            SizedBox(width: compact ? 6 : 14),
          ],
          Flexible(child: text),
        ],
      ),
    );
  }
}

/// Colors and decoration for each [SignStyle].
class _SignLook {
  const _SignLook({
    required this.scene,
    required this.panel,
    required this.foreground,
    this.border,
    this.accent,
    this.icon,
    this.iconColor,
    this.radius = 10,
    this.glow = false,
  });

  final Gradient scene;
  final Color panel;
  final Color foreground;
  final Color? border;
  final Color? accent;
  final IconData? icon;
  final Color? iconColor;
  final double radius;
  final bool glow;

  static const _street = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF2B3440), Color(0xFF59636E)],
  );
  static const _wall = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFD7D2C8), Color(0xFFB9B2A5)],
  );
  static const _station = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFCFD8DC), Color(0xFF90A4AE)],
  );

  factory _SignLook.of(SignCard card) {
    final custom = card.color == null ? null : Color(card.color!);
    switch (card.style) {
      case SignStyle.shop:
        return _SignLook(
          scene: _street,
          panel: custom ?? const Color(0xFFE5532D),
          foreground: Colors.white,
          glow: true,
        );
      case SignStyle.transit:
        return _SignLook(
          scene: _station,
          panel: custom ?? const Color(0xFF1B2A4A),
          foreground: Colors.white,
          accent: const Color(0xFFFFC107),
          icon: card.textKo.contains('출구') ? Icons.north_east : null,
          radius: 6,
        );
      case SignStyle.notice:
        return _SignLook(
          scene: _wall,
          panel: custom ?? Colors.white,
          foreground: custom == null ? const Color(0xFF263238) : Colors.white,
          border: custom == null ? const Color(0xFF263238) : null,
          radius: 8,
        );
      case SignStyle.warning:
        return _SignLook(
          scene: _wall,
          panel: custom ?? Colors.white,
          foreground: custom == null ? const Color(0xFFC62828) : Colors.white,
          border: custom == null ? const Color(0xFFC62828) : null,
          icon: custom == null ? Icons.do_not_disturb_alt : Icons.directions_run,
          radius: 8,
        );
      case SignStyle.medical:
        return _SignLook(
          scene: _street,
          panel: custom ?? const Color(0xFF2E7D32),
          foreground: Colors.white,
          icon: Icons.add_box,
          iconColor: custom == null ? Colors.white : const Color(0xFF66BB6A),
          glow: true,
        );
    }
  }
}
