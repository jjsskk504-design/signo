import 'package:flutter/material.dart';
import '../../l10n/strings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/my_signs_repository.dart';
import '../../domain/romanizer.dart';
import '../../models/sign_card.dart';
import '../../scan/sign_language.dart';
import '../../state/providers.dart';
import '../widgets/sign_editor_sheet.dart';
import '../widgets/sign_info.dart';
import '../widgets/signboard.dart';
import '../widgets/word_widgets.dart';
import 'card_photo_page.dart';

/// A sign on its own page (from the dictionary or a deck): the picture
/// whole, photo analysis, reading, meaning, breakdown, tip and when it is
/// next due. My Signs can be edited or deleted here.
class CardDetailPage extends ConsumerWidget {
  const CardDetailPage({super.key, required this.cardId});

  final String cardId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final card = ref.watch(allCardsProvider).where((c) => c.id == cardId).firstOrNull;
    if (card == null) return const Scaffold(body: SizedBox.shrink());
    final key = card.photo;
    final photo = key == null ? null : ref.watch(photoProvider(key));
    final p = ref.watch(progressProvider.select((s) => s.of(card.id)));
    final now = ref.watch(clockProvider)();
    final isMine = card.deckId == MySignsRepository.deckId;
    final theme = Theme.of(context);

    String nextReview() {
      final due = p.dueAt;
      if (p.isNew || due == null) return context.t('Not studied yet');
      if (!due.isAfter(now)) return context.t('Due for review now');
      final d = due.difference(now);
      if (d.inDays >= 1) return context.tn(d.inDays, 'Next review in {n} day', 'Next review in {n} days');
      if (d.inHours >= 1) return context.t('Next review in {n} h', {'n': d.inHours});
      return context.t('Next review in {n} min', {'n': d.inMinutes.clamp(1, 59)});
    }

    return Scaffold(
      appBar: AppBar(
        actions: [
          WordStarButton(
            id: 'card:${card.id}',
            entry: () => wordFromCard(card, ref.read(settingsProvider).uiLanguage, ref.read(clockProvider)()),
          ),
          if (isMine) ...[
            IconButton(tooltip: context.t('Edit'), icon: const Icon(Icons.edit_outlined), onPressed: () => _edit(context, ref, card)),
            IconButton(tooltip: context.t('Delete'), icon: const Icon(Icons.delete_outline), onPressed: () => _delete(context, ref, card)),
          ],
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: SizedBox(height: 260, child: Signboard(card: card)),
              ),
              if (photo != null && photo.areas.isNotEmpty) ...[
                const SizedBox(height: 10),
                Center(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.zoom_in, size: 18),
                    label: Text(context.t('Explore photo · {n}', {'n': photo.areas.length})),
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => CardPhotoPage(card: card, photo: photo, hideAnswer: false),
                    )),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              SignInfo(card: card),
              const SizedBox(height: 20),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                StatusChip(statusOf(p)),
                const SizedBox(width: 8),
                Text(nextReview(), style: theme.textTheme.bodySmall),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _edit(BuildContext context, WidgetRef ref, SignCard card) async {
    final lang = targetLanguageFor(ref.read(settingsProvider).uiLanguage);
    final draft = await showSignEditor(
      context,
      korean: card.textKo,
      meaning: localized(card.meaning, lang),
      title: context.t('Edit sign'),
    );
    if (draft == null) return;
    ref.read(mySignsProvider.notifier).update(card.copyWith(
          textKo: draft.korean,
          romanization: const Romanizer().romanize(draft.korean),
          meaning: {...card.meaning, lang: draft.meaning}..removeWhere((_, v) => v.isEmpty),
        ));
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, SignCard card) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.t('Delete “{text}”?', {'text': card.textKo})),
        content: Text(context.t('The card, its photo and its review history will be deleted.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(context.t('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(context.t('Delete'))),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    ref.read(mySignsProvider.notifier).remove(card.id);
    Navigator.of(context).pop();
  }
}
