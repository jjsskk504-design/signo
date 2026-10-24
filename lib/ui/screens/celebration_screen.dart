import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/study_log.dart';
import '../../l10n/strings.dart';
import '../../state/providers.dart';
import 'progress_page.dart';

/// Watches for a finished daily mission or new badges. The mission gets the
/// full celebration screen; a badge on its own gets a short notice at the
/// top that never blocks the swipe or review in progress.
class CelebrationListener extends ConsumerWidget {
  const CelebrationListener({super.key, required this.navigatorKey, required this.child});

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<Celebration?>(celebrationProvider, (_, c) {
      if (c == null) return;
      ref.read(celebrationProvider.notifier).state = null;
      // After the swipe or review that caused it has been laid out.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final nav = navigatorKey.currentState;
        if (nav == null) return;
        if (c.missionDone) {
          nav.push(PageRouteBuilder<void>(
            opaque: false,
            barrierColor: Colors.black54,
            pageBuilder: (context, animation, secondary) => CelebrationScreen(celebration: c),
            transitionsBuilder: (context, a, secondary, child) => FadeTransition(opacity: a, child: child),
          ));
        } else {
          final badges = [for (final b in StudyBadge.all) if (c.badges.contains(b.id)) b];
          final overlay = nav.overlay;
          if (badges.isEmpty || overlay == null) return;
          late final OverlayEntry entry;
          entry = OverlayEntry(builder: (_) => _BadgeToast(badges: badges, onDone: () => entry.remove()));
          overlay.insert(entry);
        }
      });
    });
    return child;
  }
}

/// "New badge! 🌱 First word", sliding in at the top for a few seconds.
/// Taps pass through it.
class _BadgeToast extends StatefulWidget {
  const _BadgeToast({required this.badges, required this.onDone});

  final List<StudyBadge> badges;
  final VoidCallback onDone;

  @override
  State<_BadgeToast> createState() => _BadgeToastState();
}

class _BadgeToastState extends State<_BadgeToast> with SingleTickerProviderStateMixin {
  // In, hold, out: one controller (no timers), so it settles in tests too.
  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onDone();
    })
    ..forward();

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final b = widget.badges.first;
    return Positioned(
      left: 16,
      right: 16,
      top: MediaQuery.paddingOf(context).top + 12,
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _anim,
          builder: (context, child) {
            final t = _anim.value;
            final o = t < .1 ? t / .1 : (t > .85 ? (1 - t) / .15 : 1.0);
            return Opacity(opacity: o.clamp(0.0, 1.0), child: Transform.translate(offset: Offset(0, -20 * (1 - o)), child: child));
          },
          child: Center(
            child: Material(
              elevation: 6,
              color: theme.colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(18),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(b.icon, style: const TextStyle(fontSize: 26)),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(context.t('New badge!'), style: theme.textTheme.labelMedium),
                      Text(
                        widget.badges.map((x) => context.t(x.title)).join(' · '),
                        style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Mission complete!" with falling confetti and any new badges.
class CelebrationScreen extends ConsumerStatefulWidget {
  const CelebrationScreen({super.key, required this.celebration});

  final Celebration celebration;

  @override
  ConsumerState<CelebrationScreen> createState() => _CelebrationScreenState();
}

class _CelebrationScreenState extends ConsumerState<CelebrationScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));
  final _pieces = List.generate(70, (i) => _Piece(Random(i)));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        _anim.value = 1;
      } else {
        _anim.forward();
      }
    });
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = ref.watch(missionStatsProvider);
    final c = widget.celebration;
    final badges = [for (final b in StudyBadge.all) if (c.badges.contains(b.id)) b];
    return Material(
      type: MaterialType.transparency,
      child: Stack(children: [
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(animation: _anim, builder: (context, child) => CustomPaint(painter: _Confetti(_pieces, _anim.value))),
          ),
        ),
        Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: ScaleTransition(
                scale: CurvedAnimation(parent: _anim, curve: const Interval(0, .25, curve: Curves.easeOutBack)),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(c.missionDone ? '🎉' : '🏅', style: const TextStyle(fontSize: 56)),
                      const SizedBox(height: 8),
                      Text(
                        c.missionDone ? context.t('Mission complete!') : context.t('New badge!'),
                        style: theme.textTheme.headlineSmall,
                        textAlign: TextAlign.center,
                      ),
                      if (c.missionDone) ...[
                        const SizedBox(height: 6),
                        Text(
                          context.t("You studied {n} signs today. +{bonus} XP", {'n': ref.read(settingsProvider).sessionSize, 'bonus': StudyLog.missionBonus}),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleMedium,
                        ),
                        Text(context.tn(s.streak, '{n} day streak', '{n} day streak'), style: theme.textTheme.bodyMedium),
                      ],
                      if (badges.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
                          for (final b in badges)
                            SizedBox(width: 110, height: 128, child: BadgeTile(badge: b, earnedOn: ref.read(progressProvider).log.badges[b.id])),
                        ]),
                      ],
                      const SizedBox(height: 20),
                      FilledButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.t('Keep going'))),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _Piece {
  _Piece(Random r)
      : x = r.nextDouble(),
        delay = r.nextDouble() * .35,
        speed = .7 + r.nextDouble() * .6,
        drift = (r.nextDouble() - .5) * .25,
        spin = r.nextDouble() * 12,
        size = 6 + r.nextDouble() * 6,
        color = _colors[r.nextInt(_colors.length)];

  static const _colors = [Color(0xFF0A9A00), Color(0xFFFFC107), Color(0xFFE5532D), Color(0xFF1E88E5), Color(0xFFAB47BC)];

  final double x, delay, speed, drift, spin, size;
  final Color color;
}

class _Confetti extends CustomPainter {
  _Confetti(this.pieces, this.t);

  final List<_Piece> pieces;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    for (final p in pieces) {
      final local = ((t - p.delay) / (1 - p.delay)).clamp(0.0, 1.0);
      if (local <= 0 || local >= 1) continue;
      final y = -20 + (size.height + 40) * local * p.speed;
      final x = size.width * (p.x + p.drift * local);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p.spin * local);
      canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * .55),
          Paint()..color = p.color.withValues(alpha: 1 - local * .6));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Confetti old) => old.t != t;
}
