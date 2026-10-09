import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/strings.dart';
import '../../models/sign_card.dart';
import '../../models/word_entry.dart';
import '../../scan/sign_language.dart';
import '../../state/providers.dart';
import '../../state/wordbook.dart';
import 'photo_image.dart';
import 'signboard.dart';

/// A word book entry for a study card, in the app language.
WordEntry wordFromCard(SignCard card, String uiLanguage, DateTime now) => WordEntry(
      id: 'card:${card.id}',
      text: card.textKo,
      meaning: localized(card.meaning, targetLanguageFor(uiLanguage)),
      savedAt: now,
      cardId: card.id,
    );

/// The star that saves a word to the word book or takes it out again.
/// [entry] builds the entry only when it is being saved.
class WordStarButton extends ConsumerWidget {
  const WordStarButton({super.key, required this.id, required this.entry, this.color});

  final String id;
  final WordEntry Function() entry;
  final Color? color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(wordbookProvider.select((l) => l.any((e) => e.id == id)));
    return IconButton(
      key: ValueKey('star-$id'),
      tooltip: context.t(saved ? 'Remove from my word book' : 'Save to my word book'),
      isSelected: saved,
      icon: Icon(saved ? Icons.star_rounded : Icons.star_outline_rounded, color: saved ? const Color(0xFFF5B400) : color),
      onPressed: () {
        final nowSaved = ref.read(wordbookProvider.notifier).toggle(entry());
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            duration: const Duration(seconds: 2),
            content: Text(context.t(nowSaved ? 'Saved to my word book' : 'Removed from my word book')),
          ));
      },
    );
  }
}

/// The sign picture of a saved word: the study card's sign, the photo it
/// was read from with the word outlined, or the community photo.
class WordPicture extends ConsumerWidget {
  const WordPicture({super.key, required this.entry, this.fit = BoxFit.contain, this.outline = true});

  final WordEntry entry;
  final BoxFit fit;
  final bool outline;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bg = Theme.of(context).colorScheme.surfaceContainerHigh;
    final cardId = entry.cardId;
    if (cardId != null) {
      final card = ref.watch(allCardsProvider).where((c) => c.id == cardId).firstOrNull;
      if (card != null) return Signboard(card: card, compact: true);
    }
    final photo = entry.photo;
    if (photo != null) {
      final box = entry.box;
      return ColoredBox(
        color: bg,
        child: Center(
          child: AspectRatio(
            aspectRatio: photo.width / photo.height,
            child: Stack(fit: StackFit.expand, children: [
              PhotoImage(photo, fit: BoxFit.fill),
              if (box != null && outline)
                LayoutBuilder(
                  builder: (context, c) => Stack(children: [
                    Positioned(
                      left: box.left * c.maxWidth - 3,
                      top: box.top * c.maxHeight - 3,
                      width: box.width * c.maxWidth + 6,
                      height: box.height * c.maxHeight + 6,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border.all(color: const Color(0xFF3CD43C), width: 2.5),
                          borderRadius: BorderRadius.circular(4),
                          boxShadow: const [BoxShadow(color: Color(0x99000000), spreadRadius: 1)],
                        ),
                      ),
                    ),
                  ]),
                ),
            ]),
          ),
        ),
      );
    }
    final url = entry.imageUrl;
    if (url != null) {
      return ColoredBox(
        color: bg,
        child: Image.network(
          url,
          fit: fit,
          errorBuilder: (context, error, stack) => Center(child: Icon(Icons.image_not_supported_outlined, color: Theme.of(context).colorScheme.outline)),
          loadingBuilder: (context, child, p) => p == null ? child : const Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      );
    }
    return ColoredBox(color: bg, child: Center(child: Text(entry.text, style: Theme.of(context).textTheme.headlineSmall)));
  }
}

/// "모르는 단어 / 학습 중 / 외운 단어" as a small coloured label.
class WordStatusChip extends StatelessWidget {
  const WordStatusChip(this.status, {super.key});

  final WordStatus status;

  static String label(WordStatus s) => switch (s) {
        WordStatus.unknown => "Don't know yet",
        WordStatus.learning => 'Learning',
        WordStatus.learned => 'Learned',
      };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (bg, fg) = switch (status) {
      WordStatus.unknown => (const Color(0xFFFFE6D1), const Color(0xFF8A3B00)),
      WordStatus.learning => (scheme.secondaryContainer, scheme.onSecondaryContainer),
      WordStatus.learned => (scheme.primaryContainer, scheme.onPrimaryContainer),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: ShapeDecoration(color: bg, shape: const StadiumBorder()),
      child: Text(context.t(label(status)),
          style: Theme.of(context).textTheme.labelSmall?.copyWith(color: fg, fontWeight: FontWeight.w700)),
    );
  }
}
