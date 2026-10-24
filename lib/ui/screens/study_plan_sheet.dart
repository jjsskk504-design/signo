import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/strings.dart';
import '../../models/settings.dart';
import '../../models/sign_card.dart';
import '../../state/providers.dart';
import '../../state/session_controller.dart';
import 'session_screen.dart';
import 'settings_sheet.dart' show SheetCard, SheetHead, SheetIconTile, SheetSegments;

/// Today's study before it starts: the signs it will go through (each can
/// be left out), today's goal of signs and the goal time, then 학습 시작.
/// [cards] limits the signs to choose from (a difficulty's focused study);
/// every sign when null.
Future<void> showStudyPlanSheet(BuildContext context, {List<SignCard>? cards, String? title}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => StudyPlanSheet(cards: cards, title: title),
    );

/// The signs a session started now would go through, [size] of them:
/// today's (due reviews first, then new signs, the newest photographed
/// first), or more new ones once today's are done.
List<SignCard> planFor(WidgetRef ref, {List<SignCard>? cards, required int size}) {
  final List<SignCard> from = cards ?? ref.read(allCardsProvider);
  final settings = ref.read(settingsProvider).copyWith(sessionSize: size);
  final progress = ref.read(progressProvider);
  final now = ref.read(clockProvider)();
  final recent = [for (final s in ref.read(mySignsProvider)) s.card.id];
  List<SignCard> plan({bool extra = false}) =>
      plannedQueue(cards: from, progress: progress, settings: settings, now: now, extra: extra, recent: recent);
  final today = cards == null ? plan() : const <SignCard>[];
  return today.isNotEmpty ? today : plan(extra: true);
}

class StudyPlanSheet extends ConsumerStatefulWidget {
  const StudyPlanSheet({super.key, this.cards, this.title});

  final List<SignCard>? cards;
  final String? title;

  @override
  ConsumerState<StudyPlanSheet> createState() => _StudyPlanSheetState();
}

class _StudyPlanSheetState extends ConsumerState<StudyPlanSheet> {
  /// Signs left out of today's plan by the learner.
  final _skipped = <String>{};
  late List<SignCard> _plan;

  @override
  void initState() {
    super.initState();
    _plan = planFor(ref, cards: widget.cards, size: ref.read(settingsProvider).sessionSize);
  }

  void _setGoal(int n) {
    ref.read(settingsProvider.notifier).update((s) => s.copyWith(sessionSize: n));
    setState(() => _plan = planFor(ref, cards: widget.cards, size: n));
  }

  Future<int?> _askNumber({required String title, required String unit, required int initial, required int max}) {
    final text = TextEditingController(text: '$initial');
    return showDialog<int>(
      context: context,
      builder: (context) {
        void done() {
          final n = int.tryParse(text.text.trim());
          if (n != null && n >= 1 && n <= max) Navigator.of(context).pop(n);
        }

        return AlertDialog(
          title: Text(title),
          content: TextField(
            key: const ValueKey('plan-custom-number'),
            controller: text,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(suffixText: unit, helperText: context.t('1 to {max}', {'max': max})),
            onSubmitted: (_) => done(),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.t('Cancel'))),
            FilledButton(onPressed: done, child: Text(context.t('OK'))),
          ],
        );
      },
    );
  }

  void _start() {
    final picked = [for (final c in _plan) if (!_skipped.contains(c.id)) c];
    final minutes = ref.read(settingsProvider).goalMinutes;
    final navigator = Navigator.of(context);
    if (!ref.read(sessionProvider.notifier).startWith(picked, goal: minutes > 0 ? Duration(minutes: minutes) : null)) return;
    navigator
      ..pop()
      ..push(MaterialPageRoute<void>(builder: (_) => const SessionScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final lang = s.uiLanguage;
    final picked = _plan.where((c) => !_skipped.contains(c.id)).length;
    const custom = -1;
    final goalCustom = !AppSettings.sessionSizes.contains(s.sessionSize);
    final timeCustom = !AppSettings.goalTimes.contains(s.goalMinutes);
    const gap = SizedBox(height: 10);

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: dark
            ? const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF102016), Color(0xFF0A0F0C)])
            : null,
        color: dark ? null : scheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(top: BorderSide(color: scheme.primary.withValues(alpha: .25))),
      ),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .9),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(top: 4, bottom: 14),
                  decoration: BoxDecoration(color: scheme.onSurface.withValues(alpha: .35), borderRadius: BorderRadius.circular(99)),
                ),
              ),
              Row(children: [
                const SheetIconTile(icon: Icons.today_rounded, size: 58),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(widget.title ?? context.t("Today's study"),
                        style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
                    Text(context.t('Pick the signs, your goal and a goal time.'),
                        style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                  ]),
                ),
              ]),
              const SizedBox(height: 18),
              SheetCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SheetHead(
                    icon: Icons.flag_rounded,
                    title: context.t('Daily goal'),
                    subtitle: context.t('How many signs to study a day, all in one session.'),
                  ),
                  const SizedBox(height: 12),
                  SheetSegments(
                    key: const ValueKey('plan-goal'),
                    values: const [...AppSettings.sessionSizes, custom],
                    selected: goalCustom ? custom : s.sessionSize,
                    label: (n) => n == custom ? (goalCustom ? '${s.sessionSize}' : context.t('Custom')) : '$n',
                    onChanged: (n) async {
                      if (n != custom) return _setGoal(n);
                      final typed = await _askNumber(
                          title: context.t('Daily goal'), unit: context.t('signs'), initial: s.sessionSize, max: AppSettings.maxSessionSize);
                      if (typed != null && mounted) _setGoal(typed);
                    },
                  ),
                ]),
              ),
              gap,
              SheetCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SheetHead(
                    icon: Icons.timer_outlined,
                    title: context.t('Goal time'),
                    subtitle: context.t('The clock runs while you study; at the goal you can keep going or stop.'),
                  ),
                  const SizedBox(height: 12),
                  SheetSegments(
                    key: const ValueKey('plan-time'),
                    values: const [...AppSettings.goalTimes, custom],
                    selected: timeCustom ? custom : s.goalMinutes,
                    label: (n) => switch (n) {
                      0 => context.t('None'),
                      custom => timeCustom ? context.t('{n} min', {'n': s.goalMinutes}) : context.t('Custom'),
                      _ => context.t('{n} min', {'n': n}),
                    },
                    onChanged: (n) async {
                      final notifier = ref.read(settingsProvider.notifier);
                      if (n != custom) return notifier.update((x) => x.copyWith(goalMinutes: n));
                      final typed = await _askNumber(
                          title: context.t('Goal time'),
                          unit: context.t('min'),
                          initial: s.goalMinutes == 0 ? 20 : s.goalMinutes,
                          max: AppSettings.maxGoalMinutes);
                      if (typed != null) notifier.update((x) => x.copyWith(goalMinutes: typed));
                    },
                  ),
                ]),
              ),
              gap,
              SheetCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SheetHead(
                    icon: Icons.style_rounded,
                    title: context.t('Signs to study ({n})', {'n': picked}),
                    subtitle: context.t('Signs you have not studied, those you marked to study again and your newest photos come first. Tap one to leave it out.'),
                  ),
                  const SizedBox(height: 12),
                  if (_plan.isEmpty)
                    Text(context.t('Nothing to study right now.'), style: theme.textTheme.bodyMedium)
                  else
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final c in _plan)
                        FilterChip(
                          key: ValueKey('plan-sign-${c.id}'),
                          selected: !_skipped.contains(c.id),
                          showCheckmark: true,
                          label: Text(c.textKo),
                          tooltip: localized(c.meaning, lang),
                          onSelected: (on) => setState(() => on ? _skipped.remove(c.id) : _skipped.add(c.id)),
                        ),
                    ]),
                ]),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const ValueKey('plan-start'),
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                onPressed: picked == 0 ? null : _start,
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text(context.t('Start studying')),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
