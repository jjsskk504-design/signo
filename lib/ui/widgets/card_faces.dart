import 'package:flutter/material.dart';
import '../../l10n/strings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/sign_card.dart';
import '../../models/sign_photo.dart';
import '../../scan/quality/frame_analyzer.dart' show NRect;
import '../../state/providers.dart';
import '../screens/card_photo_page.dart';
import 'photo_fill.dart';
import 'sign_info.dart';
import 'signboard.dart';
import 'word_widgets.dart';

/// Card front: the sign's photo over the whole screen, so the learner tries
/// to read it (FR-SWP-01). The photo fills the screen as far as it can with
/// the card's own sign still whole ([signFocus]): it is cropped at the sides
/// (or top and bottom), and other text on it may go, as the photo analysis
/// page shows it all. A blur of the same photo fills any room left. The
/// photo analysis button and the hint sit just above the bottom controls.
class CardFront extends ConsumerWidget {
  const CardFront({super.key, required this.card, this.insets = EdgeInsets.zero});

  final SignCard card;

  /// Room the study screen's own controls take at the top and bottom.
  final EdgeInsets insets;

  /// Height of the photo analysis button and hint under the photo.
  static const footer = 92.0;

  /// The least share of the photo's width (or height) kept when it is
  /// cropped to fill the screen, so a small photo is not blown up too far.
  static const minShown = .4;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showHint = ref.watch(settingsProvider.select((s) => s.showRomanHint));
    final key = card.photo;
    final photo = key == null ? null : ref.watch(photoProvider(key));
    final theme = Theme.of(context);
    final photoArea = EdgeInsets.only(top: insets.top, bottom: insets.bottom + footer);
    return ColoredBox(
      color: const Color(0xFF0D0F11),
      child: Stack(fit: StackFit.expand, children: [
        if (photo != null)
          PhotoFill(photo: photo, fill: true, minShown: minShown, keep: signFocus(card, photo))
        else
          Padding(
            padding: photoArea + const EdgeInsets.symmetric(horizontal: 16),
            child: Center(child: AspectRatio(aspectRatio: 4 / 3, child: Signboard(card: card))),
          ),
        // Shade under the top controls and the bottom text and buttons, so
        // they read on any photo.
        const _Shade(top: true),
        const _Shade(top: false),
        Positioned(
          left: 16,
          right: 16,
          bottom: insets.bottom + 8,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (photo != null && photo.areas.isNotEmpty)
              OutlinedButton.icon(
                key: const ValueKey('explore-photo'),
                style: OutlinedButton.styleFrom(
                  backgroundColor: Colors.black.withValues(alpha: .35),
                  foregroundColor: Colors.white,
                  side: BorderSide(color: Colors.white.withValues(alpha: .45)),
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  minimumSize: const Size(0, 44),
                ),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => CardPhotoPage(card: card, photo: photo),
                )),
                icon: const Icon(Icons.search, size: 20),
                label: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(context.t('Explore photo · {n}', {'n': photo.areas.length})),
                  const SizedBox(width: 4),
                  const Icon(Icons.chevron_right, size: 18, color: Colors.white70),
                ]),
              ),
            if (showHint)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(card.romanization, style: theme.textTheme.titleMedium?.copyWith(color: Colors.white)),
              ),
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Icon(Icons.lightbulb_outline, size: 17, color: Colors.white70),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  context.t('Can you read it? Tap to check'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white70),
                ),
              ),
            ]),
          ]),
        ),
      ]),
    );
  }
}

/// The areas of [photo] showing [card]'s own sign text, kept in view when
/// the photo is cropped; all its areas when none match.
List<NRect> signAreas(SignCard card, SignPhoto photo) {
  String plain(String s) => s.replaceAll(RegExp(r'\s'), '');
  final sign = plain(card.textKo);
  final own = [
    for (final area in photo.areas)
      if (area.text case final text?)
        if (plain(text).contains(sign) || (plain(text).length > 1 && sign.contains(plain(text)))) area.box,
  ];
  return own.isNotEmpty ? own : [for (final area in photo.areas) area.box];
}

/// What to keep in view when [photo] is cropped to fill a frame, most wanted
/// first: all its readable areas, then those showing [card]'s own sign
/// text, then only the largest of those (for a sign written more than once
/// or across the whole photo).
List<List<NRect>> signFocus(SignCard card, SignPhoto photo) {
  final all = [for (final area in photo.areas) area.box];
  if (all.isEmpty) return const [];
  final own = signAreas(card, photo);
  final largest = own.reduce((a, b) => a.area >= b.area ? a : b);
  return [all, if (own.length < all.length) own, if (own.length > 1) [largest]];
}

/// A dark fade at the top or bottom of the screen.
class _Shade extends StatelessWidget {
  const _Shade({required this.top});

  final bool top;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: top ? Alignment.topCenter : Alignment.bottomCenter,
      child: IgnorePointer(
        child: FractionallySizedBox(
          widthFactor: 1,
          heightFactor: top ? .24 : .4,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: top ? Alignment.topCenter : Alignment.bottomCenter,
                end: top ? Alignment.bottomCenter : Alignment.topCenter,
                colors: [Colors.black.withValues(alpha: top ? .55 : .75), Colors.black.withValues(alpha: 0)],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Card back: the sign, then its reading and meaning (FR-CARD-01~06), with a
/// star to keep the word in the word book, over the whole screen between
/// the study screen's controls ([insets]). A long entry scrolls.
class CardBack extends ConsumerWidget {
  const CardBack({super.key, required this.card, this.insets = EdgeInsets.zero});

  final SignCard card;

  /// Room the study screen's own controls take at the top and bottom.
  final EdgeInsets insets;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = card.photo;
    final photo = key == null ? null : ref.watch(photoProvider(key));
    return ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(16, insets.top, 16, insets.bottom + 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Stack(children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: SizedBox(
                    height: ((box.maxHeight - insets.vertical) * .42).clamp(120.0, 320.0),
                    width: double.infinity,
                    child: photo != null ? PhotoFill(photo: photo, radius: 10) : Signboard(card: card, compact: true),
                  ),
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
              Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: SignInfo(card: card)),
            ],
          ),
        ),
      ),
    );
  }
}
