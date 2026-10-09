import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/sign_card.dart';
import '../../state/providers.dart';
import '../screens/card_detail_page.dart';
import 'sign_info.dart';
import 'signboard.dart';

/// One sign in a list: its picture (whole), Korean, reading, meaning and
/// learning status. Opens the sign's detail page.
class SignTile extends ConsumerWidget {
  const SignTile({super.key, required this.card});

  final SignCard card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(settingsProvider.select((s) => s.uiLanguage));
    final status = statusOf(ref.watch(progressProvider.select((p) => p.of(card.id))));
    final theme = Theme.of(context);
    final meaning = localized(card.meaning, lang);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CardDetailPage(cardId: card.id))),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(width: 76, height: 60, child: Signboard(card: card, compact: true)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(
                    child: Text(card.textKo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(card.romanization,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.secondary)),
                  ),
                ]),
                const SizedBox(height: 2),
                Text(
                  meaning.isEmpty ? '—' : meaning,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ]),
            ),
            const SizedBox(width: 8),
            StatusChip(status),
          ]),
        ),
      ),
    );
  }
}
