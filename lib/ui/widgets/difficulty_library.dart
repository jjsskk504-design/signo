import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/study_stats.dart';
import '../../l10n/strings.dart';
import '../../models/sign_card.dart';
import '../../state/providers.dart';
import '../screens/study_plan_sheet.dart';
import '../theme.dart';
import 'sign_collection.dart' show CollectionPalette;

/// One difficulty's signs and how far the learner has come with them.
class DifficultyStats {
  const DifficultyStats(this.difficulty, this.cards, this.understood);

  final SignDifficulty difficulty;
  final List<SignCard> cards;

  /// Signs whose last answer was "아는 간판".
  final int understood;

  double get share => cards.isEmpty ? 0 : understood / cards.length;
}

/// Every sign (the app's and the learner's own) by difficulty, from the
/// real progress.
final difficultyStatsProvider = Provider<List<DifficultyStats>>((ref) {
  final cards = ref.watch(allCardsProvider);
  final levels = ref.watch(cardLevelsProvider);
  final progress = ref.watch(progressProvider);
  return [
    for (final d in SignDifficulty.values)
      () {
        final mine = [for (final c in cards) if (SignDifficulty.ofLevel(levels[c.id] ?? c.level) == d) c];
        return DifficultyStats(d, mine, mine.where((c) => markedKnown(progress.of(c.id))).length);
      }(),
  ];
});

/// The difficulty's name and what kind of signs it holds (l10n keys).
(String, String) difficultyWords(SignDifficulty d) => switch (d) {
      SignDifficulty.easy => ('Easy', 'Basic words: toilet, entrance, exit, open'),
      SignDifficulty.medium => ('Medium', 'Everyday phrases: menus, ordering, how to use a place'),
      SignDifficulty.hard => ('Hard', 'Long notices, compound phrases, cautions'),
    };

/// Signs by difficulty: for each, the signs there, those marked "아는 간판",
/// the share of them, and 집중 학습, which goes straight into a study of
/// them. [framed] sets it on a card of its own (the study tab).
class DifficultyLibrary extends ConsumerWidget {
  const DifficultyLibrary({super.key, this.framed = false});

  final bool framed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = CollectionPalette.of(context);
    final theme = Theme.of(context);
    final stats = ref.watch(difficultyStatsProvider);
    final content = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Icon(Icons.signal_cellular_alt_rounded, color: p.accent, size: 28),
        const SizedBox(width: 12),
        Expanded(
          child: Text(context.t('By difficulty'),
              style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900, color: p.text, letterSpacing: -.5)),
        ),
      ]),
      const SizedBox(height: 6),
      Text(context.t("The share of signs you marked \"I know it\". You can change a sign's difficulty on its page."),
          style: theme.textTheme.bodyMedium?.copyWith(color: p.muted)),
      const SizedBox(height: 18),
      for (final (i, s) in stats.indexed)
        Padding(
          padding: EdgeInsets.only(bottom: framed && i == stats.length - 1 ? 0 : 16),
          child: _DifficultyCard(
            stats: s,
            p: p,
            onFocus: s.cards.isEmpty ? null : () => startFocusedStudy(context, ref, s.cards),
          ),
        ),
    ]);
    if (!framed) return content;
    // A card of faint lime glass round the three.
    return Container(
      key: const ValueKey('difficulty-library'),
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: p.dark
            ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF13241A), Color(0xFF0B130E)])
            : null,
        color: p.dark ? null : p.card,
        border: Border.all(color: p.accent.withValues(alpha: p.dark ? .32 : .4), width: 1.3),
        boxShadow: p.dark ? [BoxShadow(color: AppTheme.lime.withValues(alpha: .08), blurRadius: 22)] : null,
      ),
      child: content,
    );
  }
}

/// One difficulty on a softly lit card: its icon in a rounded square of its
/// colour, the name and what it holds, and 집중 학습 at the top right; the
/// three figures between thin rules; a lime bar for the share at the foot.
/// The whole card is a button that does what 집중 학습 does: under the mouse
/// (or keyboard focus) its edge and glow brighten and it lifts a little;
/// pressed (by mouse or finger) it sinks a little.
class _DifficultyCard extends StatefulWidget {
  const _DifficultyCard({required this.stats, required this.p, required this.onFocus});

  final DifficultyStats stats;
  final CollectionPalette p;

  /// 집중 학습; null when the difficulty has no signs.
  final VoidCallback? onFocus;

  /// Green, gold and coral: the icon and the card's edge and glow.
  static const _colors = {
    SignDifficulty.easy: Color(0xFF6BE35A),
    SignDifficulty.medium: Color(0xFFF2C94C),
    SignDifficulty.hard: Color(0xFFF2615B),
  };

  @override
  State<_DifficultyCard> createState() => _DifficultyCardState();
}

class _DifficultyCardState extends State<_DifficultyCard> {
  bool _hover = false;
  bool _focused = false;
  bool _pressed = false;

  static const _motion = Duration(milliseconds: 240);

  @override
  Widget build(BuildContext context) {
    final stats = widget.stats;
    final p = widget.p;
    final theme = Theme.of(context);
    final (name, about) = difficultyWords(stats.difficulty);
    final color = _DifficultyCard._colors[stats.difficulty]!;
    final total = stats.cards.length;
    final percent = '${(stats.share * 100).round()}%';
    final radius = BorderRadius.circular(24);
    // One way to the focused study for the card, its button and the keys.
    final open = widget.onFocus;
    final lit = open != null && (_hover || _focused || _pressed);
    final still = MediaQuery.disableAnimationsOf(context);
    final motion = still ? Duration.zero : _motion;
    return LayoutBuilder(builder: (context, box) {
      // On a phone the figures take the card's whole width; on a wider
      // card they line up under the title.
      final wide = box.maxWidth >= 480;
      final focus = _FocusButton(key: ValueKey('focus-${stats.difficulty.name}'), p: p, onPressed: open);
      // Beside the title on a wide card; on a phone under the icon and the
      // button, the card's whole width, where the column beside them is too
      // narrow to read.
      final aboutText = Text(context.t(about), style: theme.textTheme.bodySmall?.copyWith(color: p.muted, height: 1.35));
      final card = AnimatedContainer(
        key: ValueKey('difficulty-${stats.difficulty.name}'),
        duration: motion,
        curve: Curves.easeOut,
        padding: EdgeInsets.fromLTRB(wide ? 20 : 16, wide ? 18 : 16, wide ? 20 : 16, wide ? 18 : 16),
        decoration: BoxDecoration(
          // Dark glass tinted with the difficulty's colour, strongest at the
          // top left; a touch lighter when lit.
          gradient: p.dark
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color.alphaBlend(color.withValues(alpha: lit ? .15 : .10), const Color(0xE60E1511)),
                    Color.alphaBlend(color.withValues(alpha: lit ? .06 : .03), const Color(0xE60A0F0C)),
                  ],
                )
              : null,
          color: p.dark ? null : Color.alphaBlend(color.withValues(alpha: lit ? .06 : 0), p.card),
          borderRadius: radius,
          // The difficulty's colour round the card, with a soft glow of it;
          // brighter when lit.
          border: Border.all(color: color.withValues(alpha: lit ? 1 : (p.dark ? .78 : .9)), width: 1.6),
          boxShadow: [
            BoxShadow(color: color.withValues(alpha: lit ? .42 : (p.dark ? .22 : .18)), blurRadius: lit ? 24 : 16),
            BoxShadow(color: Color(p.dark ? 0x40000000 : 0x14000000), blurRadius: lit ? 24 : 18, offset: Offset(0, lit ? 12 : 8)),
          ],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _DifficultyIcon(color: color),
            const SizedBox(width: 14),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  // Shrink instead of breaking a word ("Mediu/m") when the title is longer than the space.
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(context.t(name), style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900, color: p.text)),
                  ),
                  if (wide) ...[const SizedBox(height: 2), aboutText],
                ]),
              ),
            ),
            const SizedBox(width: 10),
            // Smaller on a narrow phone rather than crowding the title.
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: box.maxWidth * .42),
              child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.topRight, child: focus),
            ),
          ]),
          if (!wide) ...[const SizedBox(height: 10), aboutText],
          SizedBox(height: wide ? 18 : 16),
          Padding(
            padding: EdgeInsets.only(left: wide ? _DifficultyIcon.size + 14 : 0),
            child: IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: _Figure(label: context.t('Signs'), value: '$total', p: p)),
                _Rule(p: p),
                Expanded(child: _Figure(label: context.t('Marked "I know it"'), value: '${stats.understood}', p: p)),
                _Rule(p: p),
                Expanded(child: _Figure(label: context.t('Known share'), value: percent, p: p, accent: true)),
              ]),
            ),
          ),
          SizedBox(height: wide ? 18 : 16),
          Row(children: [
            Expanded(child: _ShareBar(share: stats.share, p: p)),
            const SizedBox(width: 12),
            ExcludeSemantics(
              child: Text(percent,
                  style: theme.textTheme.labelMedium?.copyWith(color: p.muted, fontFeatures: const [FontFeature.tabularFigures()])),
            ),
          ]),
        ]),
      );
      // Lifted a few pixels when lit, pressed in a little on a tap; still
      // with reduced motion.
      final lift = still || open == null ? 0.0 : (_pressed ? -1.0 : (lit ? -4.0 : 0.0));
      final scale = still || !_pressed ? 1.0 : .985;
      return Semantics(
        container: true,
        button: open != null,
        label: context.t('Focus on {name}', {'name': context.t(name)}),
        child: FocusableActionDetector(
          enabled: open != null,
          onShowFocusHighlight: (on) => setState(() => _focused = on),
          // Enter and Space open it, as a tap does.
          actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => open?.call())},
          child: MouseRegion(
            cursor: open == null ? MouseCursor.defer : SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hover = true),
            onExit: (_) => setState(() => _hover = false),
            child: GestureDetector(
            // The card's own taps only: one on 집중 학습 is the button's, so
            // the study opens once.
            behavior: HitTestBehavior.opaque,
            onTapDown: open == null ? null : (_) => setState(() => _pressed = true),
            onTapUp: open == null ? null : (_) => setState(() => _pressed = false),
            onTapCancel: open == null ? null : () => setState(() => _pressed = false),
            onTap: open,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: lift),
              duration: motion,
              curve: Curves.easeOut,
              builder: (context, dy, child) => Transform.translate(offset: Offset(0, dy), child: child),
              child: AnimatedScale(
                duration: still ? Duration.zero : const Duration(milliseconds: 120),
                scale: scale,
                child: card,
              ),
            ),
          ),
          ),
        ),
      );
    });
  }
}

/// The difficulty's bars in a rounded square of its colour.
class _DifficultyIcon extends StatelessWidget {
  const _DifficultyIcon({required this.color});

  final Color color;

  static const size = 52.0;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          // A dark square of the colour (dark green, olive, dark red).
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color.alphaBlend(color.withValues(alpha: .26), const Color(0xFF0B110D)), Color.alphaBlend(color.withValues(alpha: .12), const Color(0xFF0B110D))],
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: .45)),
          boxShadow: [BoxShadow(color: color.withValues(alpha: .18), blurRadius: 10)],
        ),
        child: Icon(Icons.signal_cellular_alt_rounded, color: color, size: 28),
      );
}

/// 집중 학습: a lime-edged pill on dark glass, the flame before the words
/// and a small chevron after them.
class _FocusButton extends StatelessWidget {
  const _FocusButton({super.key, required this.p, required this.onPressed});

  final CollectionPalette p;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final on = onPressed != null;
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.text,
        backgroundColor: p.dark ? Colors.black.withValues(alpha: .22) : null,
        side: BorderSide(color: p.accent.withValues(alpha: on ? .85 : .3), width: 1.3),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.fromLTRB(12, 0, 8, 0),
        minimumSize: const Size(0, 42),
        tapTargetSize: MaterialTapTargetSize.padded,
      ).copyWith(
        // A lime wash under the mouse, a stronger one while pressed.
        overlayColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.pressed)
            ? p.accent.withValues(alpha: .22)
            : states.contains(WidgetState.hovered) || states.contains(WidgetState.focused)
                ? p.accent.withValues(alpha: .1)
                : null),
        side: WidgetStateProperty.resolveWith((states) => BorderSide(
              color: p.accent.withValues(alpha: !on ? .3 : (states.contains(WidgetState.hovered) ? 1 : .85)),
              width: states.contains(WidgetState.hovered) ? 1.8 : 1.3,
            )),
      ),
      onPressed: onPressed,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.local_fire_department_rounded, color: p.accent.withValues(alpha: on ? 1 : .4), size: 20),
        const SizedBox(width: 6),
        Text(context.t('Focused study'), style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(width: 2),
        Icon(Icons.chevron_right_rounded, size: 20, color: p.text.withValues(alpha: on ? .8 : .3)),
      ]),
    );
  }
}

/// A thin upright rule between two figures.
class _Rule extends StatelessWidget {
  const _Rule({required this.p});

  final CollectionPalette p;

  @override
  Widget build(BuildContext context) => Container(
        width: 1,
        margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        color: p.text.withValues(alpha: .1),
      );
}

/// The share as a bar: lime as far as [share] reaches over a dark green
/// track; nothing filled at 0.
class _ShareBar extends StatelessWidget {
  const _ShareBar({required this.share, required this.p});

  final double share;
  final CollectionPalette p;

  @override
  Widget build(BuildContext context) {
    final value = share.clamp(0.0, 1.0);
    return Container(
      key: const ValueKey('difficulty-bar'),
      height: 10,
      decoration: BoxDecoration(color: p.dark ? const Color(0xFF1B2A21) : p.track, borderRadius: BorderRadius.circular(99)),
      alignment: Alignment.centerLeft,
      child: value == 0
          ? null
          : FractionallySizedBox(
              key: const ValueKey('difficulty-bar-fill'),
              widthFactor: value,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: p.dark ? [AppTheme.limeDeep, AppTheme.lime] : [p.accent, p.accent]),
                  borderRadius: BorderRadius.circular(99),
                  // A faint lime glow along the filled part.
                  boxShadow: p.dark ? [BoxShadow(color: AppTheme.lime.withValues(alpha: .35), blurRadius: 8)] : null,
                ),
              ),
            ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.label, required this.value, required this.p, this.accent = false});

  final String label;
  final String value;
  final CollectionPalette p;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(value,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w900,
              color: accent ? p.accent : p.text,
              height: 1.15,
              fontFeatures: const [FontFeature.tabularFigures()],
            )),
      ),
      const SizedBox(height: 2),
      Text(label, maxLines: 2, style: theme.textTheme.labelMedium?.copyWith(color: p.muted, height: 1.3)),
    ]);
  }
}
