import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/strings.dart';
import '../../models/sign_card.dart';
import '../../state/providers.dart';
import '../screens/card_detail_page.dart';
import 'photo_image.dart';
import 'sign_info.dart';
import 'signboard.dart';

/// One sign in a list, as a wide card: its photo on the left, the Korean
/// with its reading and the meaning in the middle, and its learning status
/// and a chevron on the right. Opens the sign's detail page.
class SignTile extends ConsumerWidget {
  const SignTile({super.key, required this.card});

  final SignCard card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(settingsProvider.select((s) => s.uiLanguage));
    final status = statusOf(ref.watch(progressProvider.select((p) => p.of(card.id))));
    final key = card.photo;
    final photo = key == null ? null : ref.watch(photoProvider(key));
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final meaning = localized(card.meaning, lang);
    return Material(
      color: scheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: scheme.onSurface.withValues(alpha: .1)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CardDetailPage(cardId: card.id))),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
          child: Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                width: 92,
                height: 68,
                child: photo != null ? PhotoImage(photo, fit: BoxFit.cover, cacheWidth: 280) : Signboard(card: card, compact: true),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                  Flexible(
                    child: Text(card.textKo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(card.romanization,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(color: scheme.primary, fontWeight: FontWeight.w600)),
                  ),
                ]),
                const SizedBox(height: 4),
                Text(
                  meaning.isEmpty ? '—' : meaning,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ]),
            ),
            const SizedBox(width: 8),
            StatusPill(status),
            const SizedBox(width: 8),
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: scheme.onSurface.withValues(alpha: .05),
                border: Border.all(color: scheme.onSurface.withValues(alpha: .1)),
              ),
              child: Icon(Icons.chevron_right_rounded, size: 22, color: scheme.onSurface),
            ),
          ]),
        ),
      ),
    );
  }
}

/// How well a sign is known, as an outlined pill with an icon: learning in
/// orange with a flame, new in dark green with a card, known and mastered
/// in the accent.
class StatusPill extends StatelessWidget {
  const StatusPill(this.status, {super.key});

  final SignStatus status;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    const orange = Color(0xFFFFA62B);
    final (label, icon, fg, bg, edge) = switch (status) {
      SignStatus.learning => (
          context.t('Learning'),
          Icons.local_fire_department_rounded,
          dark ? orange : const Color(0xFF9A4A00),
          orange.withValues(alpha: dark ? .12 : .16),
          orange.withValues(alpha: .75),
        ),
      SignStatus.fresh => (
          context.t('New'),
          Icons.style_outlined,
          scheme.onSurface.withValues(alpha: .85),
          dark ? const Color(0xFF14231A) : scheme.surfaceContainerHigh,
          dark ? const Color(0xFF2B4A33) : scheme.outlineVariant,
        ),
      SignStatus.known => (
          context.t('Known'),
          Icons.check_rounded,
          scheme.primary,
          scheme.primary.withValues(alpha: .12),
          scheme.primary.withValues(alpha: .6),
        ),
      SignStatus.mastered => (
          context.t('Mastered'),
          Icons.workspace_premium_rounded,
          scheme.onPrimary,
          scheme.primary,
          scheme.primary,
        ),
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(9, 5, 11, 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99), border: Border.all(color: edge, width: 1.3)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 16, color: status == SignStatus.learning ? orange : fg),
        const SizedBox(width: 4),
        Text(label, maxLines: 1, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: fg, fontWeight: FontWeight.w800)),
      ]),
    );
  }
}
