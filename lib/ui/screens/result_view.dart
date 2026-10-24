import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/review_when.dart';
import '../../l10n/strings.dart';
import '../../models/sign_card.dart';
import '../../state/providers.dart';
import '../../state/session_controller.dart';
import '../theme.dart';
import '../widgets/photo_image.dart';
import '../widgets/sign_info.dart' show statusOf;
import '../widgets/sign_tile.dart' show StatusPill;
import '../widgets/signboard.dart';
import 'card_detail_page.dart';
import 'session_screen.dart' show clockText;

/// SCR-05: session summary (FR-SWP-11). A cheer with a little confetti and
/// the streak; the signs known and to review side by side; this session as
/// measured; when the next review comes; then the signs to review, each
/// opening its page.
class ResultView extends ConsumerWidget {
  const ResultView({super.key, required this.session});

  final SessionState session;

  /// Blue for the signs known, orange for those to review.
  static const known = Color(0xFF3D9BFF);
  static const review = Color(0xFFFF9A2E);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final progress = ref.watch(progressProvider);
    final missed = session.missedCards;
    final knownCount = session.knownCount;
    final total = knownCount + session.unknownCount;
    final streak = ref.watch(homeStatsProvider.select((s) => s.streak));

    // Earliest upcoming review among the cards studied in this session.
    final nextDue = session.firstAnswers
        .map((r) => progress.of(r.card.id).dueAt)
        .whereType<DateTime>()
        .fold<DateTime?>(null, (a, b) => a == null || b.isBefore(a) ? b : a);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: DecoratedBox(
        decoration: AppTheme.page(scheme),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                children: [
                  Text(context.t('Session complete'),
                      style: theme.textTheme.titleSmall?.copyWith(color: scheme.onSurfaceVariant, fontWeight: FontWeight.w700)),
                  _Cheer(perfect: knownCount == total, streak: streak),
                  const SizedBox(height: 22),
                  LayoutBuilder(builder: (context, box) {
                    // Half a phone's width leaves the label little room beside
                    // the icon, so the icon gets smaller there.
                    final compact = box.maxWidth < 420;
                    final a = _Tally(
                      key: const ValueKey('result-known'),
                      color: known,
                      icon: Icons.lightbulb_rounded,
                      value: knownCount,
                      label: context.t('Knew'),
                      compact: compact,
                    );
                    final b = _Tally(
                      key: const ValueKey('result-review'),
                      color: review,
                      icon: Icons.filter_none_rounded,
                      value: session.unknownCount,
                      label: context.t('To review'),
                      compact: compact,
                    );
                    // Side by side, or one over the other on the narrowest phones.
                    if (box.maxWidth < 300) return Column(children: [a, const SizedBox(height: 12), b]);
                    // The same height, even when only one label takes two lines.
                    return IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [Expanded(child: a), const SizedBox(width: 14), Expanded(child: b)],
                      ),
                    );
                  }),
                  const SizedBox(height: 16),
                  SessionTimeSummary(session: session),
                  if (nextDue != null) ...[
                    const SizedBox(height: 16),
                    _NextReview(due: nextDue, now: ref.read(clockProvider)()),
                  ],
                  if (missed.isNotEmpty) ...[
                    const SizedBox(height: 26),
                    _ToReview(cards: missed),
                  ],
                  const SizedBox(height: 26),
                  FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                    onPressed: () {
                      // Today's study first; once that is done, more new signs
                      // as on home ("Learn more signs").
                      final sessions = ref.read(sessionProvider.notifier);
                      if (sessions.start(goal: session.goal) || sessions.startExtra(goal: session.goal)) return;
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.t("You've studied every sign for now."))));
                      Navigator.of(context).pop();
                    },
                    child: Text(context.t('Keep going')),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(context.t('Back to home')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 👏 with a soft lime glow and a little confetti, "잘했어요!" with its end in
/// lime, a line of encouragement and the streak.
class _Cheer extends StatelessWidget {
  const _Cheer({required this.perfect, required this.streak});

  final bool perfect;
  final int streak;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final title = perfect ? context.t('Perfect!') : context.t('Nice work!');
    // The last word in lime ("Nice work!"), or the second half of a title
    // with no spaces ("잘했어요!").
    final cut = title.contains(' ') ? title.lastIndexOf(' ') + 1 : title.length - (title.length + 1) ~/ 2;
    return Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
      const Positioned.fill(child: IgnorePointer(child: _Confetti())),
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Column(children: [
          Container(
            width: 104,
            height: 104,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [scheme.primary.withValues(alpha: .28), scheme.primary.withValues(alpha: 0)]),
            ),
            child: Text(perfect ? '🎉' : '👏', style: const TextStyle(fontSize: 64)),
          ),
          Text.rich(
            TextSpan(
              style: theme.textTheme.displayMedium?.copyWith(fontWeight: FontWeight.w900, letterSpacing: -1.2),
              children: [
                TextSpan(text: title.substring(0, cut)),
                TextSpan(text: title.substring(cut), style: TextStyle(color: scheme.primary)),
              ],
            ),
            textAlign: TextAlign.center,
            semanticsLabel: title,
          ),
          const SizedBox(height: 6),
          Text(context.t('You studied again today!'),
              textAlign: TextAlign.center, style: theme.textTheme.titleMedium?.copyWith(color: scheme.onSurfaceVariant)),
          if (streak > 0) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 6, 16, 6),
              decoration: ShapeDecoration(
                color: scheme.onSurface.withValues(alpha: .06),
                shape: StadiumBorder(side: BorderSide(color: scheme.onSurface.withValues(alpha: .1))),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.local_fire_department, color: Color(0xFFFF6A3D), size: 22),
                const SizedBox(width: 6),
                Text(context.t('{n} day streak', {'n': streak}), style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
              ]),
            ),
          ],
        ]),
      ),
    ]);
  }
}

/// A few pieces of confetti round the cheer, drifting a little into place
/// once; still with reduced motion. Behind everything, never in the way.
class _Confetti extends StatefulWidget {
  const _Confetti();

  @override
  State<_Confetti> createState() => _ConfettiState();
}

class _ConfettiState extends State<_Confetti> with SingleTickerProviderStateMixin {
  late final AnimationController _drop = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _drop.value = 1;
    } else if (!_drop.isAnimating && _drop.value == 0) {
      _drop.forward();
    }
  }

  @override
  void dispose() {
    _drop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: AnimatedBuilder(
          animation: _drop,
          builder: (context, _) => CustomPaint(painter: _ConfettiPainter(Curves.easeOut.transform(_drop.value))),
        ),
      );
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.t);

  /// 0 → 1 as the pieces drift into place.
  final double t;

  static const _colors = [Color(0xFFB9F64A), Color(0xFFFFC83D), Color(0xFF3D9BFF), Color(0xFF65F542)];

  @override
  void paint(Canvas canvas, Size size) {
    // The same pieces every time, in the free space either side of the cheer.
    final random = math.Random(7);
    for (var i = 0; i < 14; i++) {
      final left = i.isEven;
      final x = left ? size.width * (.06 + random.nextDouble() * .24) : size.width * (.7 + random.nextDouble() * .24);
      final y = size.height * (.05 + random.nextDouble() * .5) - (1 - t) * 24;
      final paint = Paint()..color = _colors[i % _colors.length].withValues(alpha: .85 * t);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(random.nextDouble() * math.pi + t * .6);
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-5, -2.5, 10, 5), const Radius.circular(1.5)), paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}

/// One count on dark glass edged in [color]: its icon in a round, the
/// number large, the label under it.
class _Tally extends StatelessWidget {
  const _Tally({super.key, required this.color, required this.icon, required this.value, required this.label, this.compact = false});

  final Color color;
  final IconData icon;
  final int value;
  final String label;

  /// A smaller icon, for a card half a phone wide.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 20, 14, 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color.withValues(alpha: dark ? .16 : .1), color.withValues(alpha: dark ? .04 : .03)],
        ),
        border: Border.all(color: color.withValues(alpha: .8), width: 1.6),
        boxShadow: [BoxShadow(color: color.withValues(alpha: dark ? .25 : .15), blurRadius: 16)],
      ),
      child: Row(children: [
        Container(
          width: compact ? 46 : 60,
          height: compact ? 46 : 60,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color.withValues(alpha: .16),
            border: Border.all(color: color.withValues(alpha: .35)),
          ),
          child: Icon(icon, color: color, size: compact ? 26 : 32),
        ),
        SizedBox(width: compact ? 10 : 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text('$value',
                  style: theme.textTheme.displaySmall?.copyWith(color: color, fontWeight: FontWeight.w900, height: 1.05, fontSize: 44)),
            ),
            // A second line rather than "…" when the label does not fit.
            Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleSmall),
          ]),
        ),
      ]),
    );
  }
}

/// How this session went in time, as measured: the goal time, the time
/// actually studied, the signs looked at and how they were marked, the
/// time per sign and whether the goal time was reached, one row each
/// with its icon, between thin rules, on a lime-edged card.
class SessionTimeSummary extends ConsumerWidget {
  const SessionTimeSummary({super.key, required this.session});

  final SessionState session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final now = ref.read(clockProvider)();
    final studied = session.elapsed(now);
    final checked = session.checkedCount;
    final goal = session.goal;
    final perSign = checked == 0 ? null : Duration(milliseconds: studied.inMilliseconds ~/ checked);
    final rule = Divider(height: 1, thickness: 1, color: scheme.onSurface.withValues(alpha: .08));
    Widget row(IconData icon, String label, String value, {Key? key, Color? color, Color? iconColor}) => Padding(
          key: key,
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Row(children: [
            Icon(icon, size: 22, color: iconColor ?? scheme.primary),
            const SizedBox(width: 14),
            Expanded(child: Text(label, style: theme.textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant))),
            const SizedBox(width: 10),
            Text(value,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: color,
                  fontFeatures: const [FontFeature.tabularFigures()],
                )),
          ]),
        );
    final rows = <Widget>[
      row(Icons.track_changes_rounded, context.t('Goal time'), goal == null ? context.t('None') : context.t('{n} min', {'n': goal.inMinutes})),
      row(Icons.play_arrow_rounded, context.t('Time studied'), durationText(context, studied), key: const ValueKey('summary-studied')),
      row(Icons.visibility_rounded, context.t('Signs checked'), context.tn(checked, '{n} sign', '{n} signs')),
      row(Icons.lightbulb_outline_rounded, context.t('Marked "I know it"'), context.tn(session.knownCount, '{n} sign', '{n} signs'),
          iconColor: ResultView.known),
      row(Icons.sync_rounded, context.t('Marked "Study later"'), context.tn(session.unknownCount, '{n} sign', '{n} signs'),
          iconColor: ResultView.review),
      row(Icons.bar_chart_rounded, context.t('Time per sign'), perSign == null ? '–' : durationText(context, perSign)),
      if (goal != null)
        row(
          Icons.emoji_events_rounded,
          context.t('Reached the goal time'),
          studied >= goal ? context.t('Reached') : context.t('Not reached ({left} left)', {'left': clockText(goal - studied)}),
          key: const ValueKey('summary-goal'),
          color: scheme.primary,
          iconColor: const Color(0xFFFFC83D),
        ),
    ];
    return Container(
      key: const ValueKey('session-time-summary'),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: dark ? const Color(0xFF0D1410) : scheme.surfaceContainerLowest,
        border: Border.all(color: scheme.primary.withValues(alpha: .6), width: 1.4),
        boxShadow: [BoxShadow(color: scheme.primary.withValues(alpha: dark ? .16 : .1), blurRadius: 18)],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(Icons.timer_outlined, size: 26, color: scheme.primary),
          const SizedBox(width: 8),
          Expanded(child: Text(context.t('This session'), style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900))),
          Icon(Icons.signal_cellular_alt_rounded, size: 24, color: scheme.primary.withValues(alpha: .45)),
        ]),
        const SizedBox(height: 4),
        for (var i = 0; i < rows.length; i++) ...[if (i > 0) rule, rows[i]],
      ]),
    );
  }
}

/// When the next review of these signs comes, on its own card: a clock,
/// a thin rule, and the time in lime.
class _NextReview extends StatelessWidget {
  const _NextReview({required this.due, required this.now});

  final DateTime due;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final when = reviewWhen(due, now);
    final (lead, time, tail) = when.unit == ReviewUnit.now
        ? (context.t('You can review them now'), '', '')
        : () {
            final at = _relative(context, when);
            final line = context.t('Next review starts {when}', {'when': '\u0000'});
            final i = line.indexOf('\u0000');
            return (line.substring(0, i), at, line.substring(i + 1));
          }();
    return Container(
      key: const ValueKey('result-next-review'),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        color: dark ? const Color(0xFF0D1410) : scheme.surfaceContainerLowest,
        border: Border.all(color: scheme.primary.withValues(alpha: .35), width: 1.2),
      ),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.schedule_rounded, color: scheme.primary, size: 26),
        Container(width: 1, height: 26, margin: const EdgeInsets.symmetric(horizontal: 14), color: scheme.onSurface.withValues(alpha: .18)),
        Flexible(
          child: Text.rich(
            TextSpan(style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600), children: [
              TextSpan(text: lead),
              TextSpan(text: time, style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w900)),
              TextSpan(text: tail),
            ]),
          ),
        ),
      ]),
    );
  }

  static String _relative(BuildContext context, ReviewWhen when) => switch (when.unit) {
        ReviewUnit.now => context.t('now'),
        ReviewUnit.minutes => context.t('in {n} min', {'n': when.n}),
        ReviewUnit.hours => context.t('in {n} h', {'n': when.n}),
        ReviewUnit.days => when.n == 1 ? context.t('tomorrow') : context.t('in {n} days', {'n': when.n}),
      };
}

/// The signs to review: a heading with its icon, the first few as wide
/// cards, and "See all" for the rest when there are more.
class _ToReview extends StatefulWidget {
  const _ToReview({required this.cards});

  final List<SignCard> cards;

  @override
  State<_ToReview> createState() => _ToReviewState();
}

class _ToReviewState extends State<_ToReview> {
  static const _first = 3;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final cards = _all ? widget.cards : widget.cards.take(_first).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Icon(Icons.collections_bookmark_rounded, color: scheme.primary, size: 28),
        const SizedBox(width: 10),
        Expanded(child: Text(context.t('Signs to review'), style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900))),
        if (widget.cards.length > _first)
          TextButton(
            key: const ValueKey('result-review-all'),
            style: TextButton.styleFrom(foregroundColor: scheme.onSurface),
            onPressed: () => setState(() => _all = !_all),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(_all ? context.t('Show less') : context.t('See all'), style: const TextStyle(fontWeight: FontWeight.w700)),
              Icon(_all ? Icons.expand_less_rounded : Icons.chevron_right_rounded, size: 22),
            ]),
          ),
      ]),
      const SizedBox(height: 10),
      for (final card in cards) ...[_ReviewRow(card: card), const SizedBox(height: 10)],
    ]);
  }
}

/// A sign to review as a wide card: its photo, the Korean with its reading
/// and meaning, its status (learning, in orange) and an arrow. Opens the
/// sign's page, as the sign lists do.
class _ReviewRow extends ConsumerWidget {
  const _ReviewRow({required this.card});

  final SignCard card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final lang = ref.watch(settingsProvider.select((s) => s.uiLanguage));
    final status = statusOf(ref.watch(progressProvider.select((p) => p.of(card.id))));
    final key = card.photo;
    final photo = key == null ? null : ref.watch(photoProvider(key));
    final meaning = localized(card.meaning, lang);
    final arrow = Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: scheme.onSurface.withValues(alpha: .05),
        border: Border.all(color: scheme.onSurface.withValues(alpha: .18)),
      ),
      child: Icon(Icons.chevron_right_rounded, size: 24, color: scheme.onSurface),
    );
    return Material(
      key: ValueKey('result-review-${card.id}'),
      color: dark ? const Color(0xFF0D1410) : scheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: scheme.onSurface.withValues(alpha: .14)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CardDetailPage(cardId: card.id))),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: LayoutBuilder(builder: (context, box) {
            // The status beside the arrow on a wide card, under the reading on a phone.
            final wide = box.maxWidth >= 440;
            return Row(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: SizedBox(
                  width: wide ? 112 : 92,
                  height: wide ? 84 : 72,
                  child: photo != null ? PhotoImage(photo, fit: BoxFit.cover, cacheWidth: 300) : Signboard(card: card, compact: true),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(card.textKo, maxLines: 2, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
                  Text(card.romanization,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(color: scheme.primary, fontWeight: FontWeight.w700)),
                  if (!wide) ...[
                    const SizedBox(height: 4),
                    // Smaller rather than cut on the narrowest phones.
                    FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: StatusPill(status)),
                  ],
                  const SizedBox(height: 4),
                  Text(meaning.isEmpty ? '—' : meaning,
                      maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                ]),
              ),
              const SizedBox(width: 10),
              if (wide) ...[StatusPill(status), const SizedBox(width: 10)],
              arrow,
            ]);
          }),
        ),
      ),
    );
  }
}

/// "4분 32초", "4 min 32 s", "32 s".
String durationText(BuildContext context, Duration d) {
  final m = d.inMinutes, s = d.inSeconds % 60;
  if (m == 0) return context.t('{s} s', {'s': s});
  return context.t('{m} min {s} s', {'m': m, 's': s});
}
