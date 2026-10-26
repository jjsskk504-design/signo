import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/strings.dart';
import '../../models/deck.dart';
import '../../models/settings.dart';
import '../../models/sign_card.dart';
import '../../state/providers.dart';
import '../../state/session_controller.dart';
import 'session_screen.dart';
import '../widgets/sign_collection.dart' show categoryEdge, categoryLook;
import 'settings_sheet.dart' show SheetCard, SheetHead, SheetIconTile, SheetSegments;

/// Today's study before it starts: today's goal of signs, the goal time and
/// the category to study (all of them, or one), then 학습 시작. The signs
/// themselves are picked for the learner and only shown.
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
/// first), or more new ones once today's are done; only those of [deckId]
/// when given.
List<SignCard> planFor(WidgetRef ref, {List<SignCard>? cards, required int size, String? deckId}) {
  final List<SignCard> from = [for (final c in cards ?? ref.read(allCardsProvider)) if (deckId == null || c.deckId == deckId) c];
  final settings = ref.read(settingsProvider).copyWith(sessionSize: size);
  final progress = ref.read(progressProvider);
  final now = ref.read(clockProvider)();
  final recent = [for (final s in ref.read(mySignsProvider)) s.card.id];
  List<SignCard> plan({bool extra = false}) =>
      plannedQueue(cards: from, progress: progress, settings: settings, now: now, extra: extra, recent: recent);
  final today = cards == null ? plan() : const <SignCard>[];
  return today.isNotEmpty ? today : plan(extra: true);
}

/// 집중 학습: straight into a swipe session of [cards] (as many as today's
/// goal, those due and not yet studied first), without the plan sheet.
void startFocusedStudy(BuildContext context, WidgetRef ref, List<SignCard> cards) {
  final s = ref.read(settingsProvider);
  final plan = planFor(ref, cards: cards, size: s.sessionSize);
  final goal = s.goalMinutes > 0 ? Duration(minutes: s.goalMinutes) : null;
  if (plan.isEmpty || !ref.read(sessionProvider.notifier).startWith(plan, goal: goal)) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(context.t('Nothing to study right now.'))));
    return;
  }
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SessionScreen()));
}

class StudyPlanSheet extends ConsumerStatefulWidget {
  const StudyPlanSheet({super.key, this.cards, this.title});

  final List<SignCard>? cards;
  final String? title;

  @override
  ConsumerState<StudyPlanSheet> createState() => _StudyPlanSheetState();
}

class _StudyPlanSheetState extends ConsumerState<StudyPlanSheet> {
  /// The category chosen; null for all of them.
  String? _deck;
  late List<SignCard> _plan;

  @override
  void initState() {
    super.initState();
    _plan = _planned();
  }

  List<SignCard> _planned() => planFor(ref, cards: widget.cards, size: ref.read(settingsProvider).sessionSize, deckId: _deck);

  void _setGoal(int n) {
    ref.read(settingsProvider.notifier).update((s) => s.copyWith(sessionSize: n));
    setState(() => _plan = _planned());
  }

  void _setDeck(String? id) => setState(() {
        _deck = id;
        _plan = _planned();
      });

  /// The categories with signs to offer: the app's, then the learner's own.
  List<Deck> _decks() {
    final List<SignCard> from = widget.cards ?? ref.read(allCardsProvider);
    final ids = {for (final c in from) c.deckId};
    return [
      for (final d in [...?ref.read(decksProvider).valueOrNull, ref.read(myDeckProvider)])
        if (ids.contains(d.id)) d,
    ];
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
    final picked = _plan;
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
    final picked = _plan.length;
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
                    Text(context.t('Set your goal, a goal time and a category.'),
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
                    icon: Icons.grid_view_rounded,
                    title: context.t('Category to study'),
                    subtitle: context.t('Pick one, and its signs are chosen for you: those not studied yet and those to study again first.'),
                  ),
                  const SizedBox(height: 12),
                  // One choice: all categories, or one of them.
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    ChoiceChip(
                      key: const ValueKey('plan-category-all'),
                      selected: _deck == null,
                      avatar: Icon(Icons.apps_rounded, size: 18, color: _deck == null ? scheme.onPrimary : scheme.primary),
                      label: Text(context.t('All categories')),
                      showCheckmark: false,
                      onSelected: (_) => _setDeck(null),
                    ),
                    for (final d in _decks())
                      () {
                        final color = categoryEdge[d.id] ?? categoryLook[d.id]?.$2 ?? scheme.primary;
                        final on = _deck == d.id;
                        return ChoiceChip(
                          key: ValueKey('plan-category-${d.id}'),
                          selected: on,
                          avatar: Icon(categoryLook[d.id]?.$1 ?? Icons.photo_camera_rounded, size: 18, color: on ? scheme.onPrimary : color),
                          label: Text(localized(d.title, lang)),
                          showCheckmark: false,
                          side: BorderSide(color: on ? Colors.transparent : color.withValues(alpha: .5)),
                          onSelected: (_) => _setDeck(d.id),
                        );
                      }(),
                  ]),
                  const SizedBox(height: 14),
                  // The signs it will go through, to see, not to pick.
                  Container(
                    key: const ValueKey('plan-signs'),
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    decoration: BoxDecoration(
                      color: scheme.onSurface.withValues(alpha: .04),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: scheme.onSurface.withValues(alpha: .08)),
                    ),
                    child: _plan.isEmpty
                        ? Text(context.t('Nothing to study right now.'), style: theme.textTheme.bodyMedium)
                        : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(context.t('Signs to study ({n})', {'n': picked}),
                                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800, color: scheme.primary)),
                            const SizedBox(height: 4),
                            Text(
                              [for (final c in _plan) c.textKo].join(' · '),
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant, height: 1.4),
                            ),
                          ]),
                  ),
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
