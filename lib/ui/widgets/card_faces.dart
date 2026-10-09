import 'package:flutter/material.dart';
import '../../l10n/strings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/sign_card.dart';
import '../../state/providers.dart';
import '../screens/card_photo_page.dart';
import 'sign_info.dart';
import 'signboard.dart';
import 'word_widgets.dart';

/// Shared rounded card shell.
class CardShell extends StatelessWidget {
  const CardShell({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 20, offset: Offset(0, 10))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: ColoredBox(color: scheme.surfaceContainerLowest, child: child),
      ),
    );
  }
}

/// Card front: just the sign, so the learner tries to read it (FR-SWP-01).
class CardFront extends ConsumerWidget {
  const CardFront({super.key, required this.card});

  final SignCard card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showHint = ref.watch(settingsProvider.select((s) => s.showRomanHint));
    final key = card.photo;
    final photo = key == null ? null : ref.watch(photoProvider(key));
    final theme = Theme.of(context);
    return CardShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: Signboard(card: card)),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
            child: Column(
              children: [
                if (photo != null && photo.areas.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: OutlinedButton.icon(
                      key: const ValueKey('explore-photo'),
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => CardPhotoPage(card: card, photo: photo),
                      )),
                      icon: const Icon(Icons.zoom_in, size: 18),
                      label: Text(context.t('Explore photo · {n}', {'n': photo.areas.length})),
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
                    Icon(Icons.touch_app_outlined, size: 18, color: theme.colorScheme.outline),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        context.t('Can you read it? Tap to check'),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.outline),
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
  const CardBack({super.key, required this.card});

  final SignCard card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return CardShell(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Stack(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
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
