import 'package:flutter/material.dart';
import '../../l10n/strings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/sign_card.dart';
import '../../state/providers.dart';
import '../screens/card_photo_page.dart';
import 'photo_image.dart';
import 'sign_info.dart';
import 'signboard.dart';
import 'word_widgets.dart';

/// Phones shorter than this get tighter spacing so the photo stays large.
bool _short(BuildContext context) => MediaQuery.sizeOf(context).height < 700;

/// Shared rounded card shell. It is as tall as its content (up to the space
/// it is given) and sits centred there, so a wide photo leaves no empty
/// band inside the card. [header] runs along the top edge.
class CardShell extends StatelessWidget {
  const CardShell({super.key, this.header, required this.child});

  final Widget? header;

  /// The card's body; it may take the room left under the header.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final short = _short(context);
    final radius = BorderRadius.circular(24);
    return Center(
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLowest,
          borderRadius: radius,
          boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 24, offset: Offset(0, 10))],
        ),
        foregroundDecoration: BoxDecoration(borderRadius: radius, border: Border.all(color: scheme.outlineVariant)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (header != null) Padding(padding: EdgeInsets.fromLTRB(16, short ? 12 : 14, 16, short ? 10 : 12), child: header),
            Flexible(child: child),
          ],
        ),
      ),
    );
  }
}

/// Card front: just the sign, so the learner tries to read it (FR-SWP-01).
/// The photo is as wide as the card and keeps its own shape, never cropped;
/// on a short screen it shrinks to fit rather than pushing the rest out.
class CardFront extends ConsumerWidget {
  const CardFront({super.key, required this.card, this.header});

  final SignCard card;

  /// Shown along the card's top edge (the session's progress).
  final Widget? header;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showHint = ref.watch(settingsProvider.select((s) => s.showRomanHint));
    final key = card.photo;
    final photo = key == null ? null : ref.watch(photoProvider(key));
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final short = _short(context);
    final picture = photo != null
        ? AspectRatio(aspectRatio: photo.width / photo.height, child: PhotoImage(photo, semanticLabel: 'Korean sign photo'))
        : AspectRatio(aspectRatio: 4 / 3, child: Signboard(card: card));
    return CardShell(
      header: header,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: Padding(
              padding: EdgeInsets.fromLTRB(8, header == null ? 8 : 0, 8, 0),
              child: Align(heightFactor: 1, child: ClipRRect(borderRadius: BorderRadius.circular(18), child: picture)),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(16, short ? 12 : 16, 16, short ? 12 : 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (photo != null && photo.areas.isNotEmpty)
                  Padding(
                    padding: EdgeInsets.only(bottom: short ? 8 : 12),
                    child: OutlinedButton.icon(
                      key: const ValueKey('explore-photo'),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: scheme.onSurface.withValues(alpha: .04),
                        foregroundColor: scheme.onSurface,
                        side: BorderSide(color: scheme.outline.withValues(alpha: .6)),
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                        minimumSize: Size(0, short ? 42 : 46),
                      ),
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => CardPhotoPage(card: card, photo: photo),
                      )),
                      icon: const Icon(Icons.search, size: 20),
                      label: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(context.t('Explore photo · {n}', {'n': photo.areas.length})),
                        const SizedBox(width: 4),
                        Icon(Icons.chevron_right, size: 18, color: scheme.onSurfaceVariant),
                      ]),
                    ),
                  ),
                if (showHint)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(card.romanization, style: theme.textTheme.titleMedium),
                  ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.lightbulb_outline, size: 17, color: scheme.onSurfaceVariant),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        context.t('Can you read it? Tap to check'),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Card back: the sign small, then its reading and meaning (FR-CARD-01~06),
/// with a star to keep the word in the word book.
class CardBack extends ConsumerWidget {
  const CardBack({super.key, required this.card, this.header});

  final SignCard card;

  /// Shown along the card's top edge, as on the front.
  final Widget? header;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return CardShell(
      header: header,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, header == null ? 16 : 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Stack(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: SizedBox(height: 120, width: double.infinity, child: Signboard(card: card, compact: true)),
              ),
              Positioned(
                top: 4,
                right: 4,
                child: Material(
                  color: Theme.of(context).colorScheme.surfaceContainerLowest.withValues(alpha: .9),
                  shape: const CircleBorder(),
                  child: WordStarButton(
                    id: 'card:${card.id}',
                    entry: () => wordFromCard(card, ref.read(settingsProvider).uiLanguage, ref.read(clockProvider)()),
                  ),
                ),
              ),
            ]),
            const SizedBox(height: 16),
            SignInfo(card: card),
          ],
        ),
      ),
    );
  }
}
