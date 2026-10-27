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
  if (plan.isEmpty || !ref.read(sessionProvider.notifier).startWith(plan, goal: goal, scope: {for (final c in cards) c.id})) {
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
  /// The goals offered as buttons; any other number is set on the slider.
  static const goals = [5, 10, 15, 20, 30];

  /// The category chosen; null for all of them.
  String? _deck;

  /// The goal the learner asked for (the saved daily goal, or the
  /// slider's); the goal studied is [_goal], which never asks for more signs
  /// than the category has to study.
  late int _wanted;

  /// Whether the goal is set on the slider (직접 설정).
  late bool _custom;

  /// How many signs the chosen category has to study now, by the study's
  /// own rules (due reviews, then new signs within today's limit; more new
  /// ones once today's are done): the most a goal can be.
  late int _available;
  late List<SignCard> _plan;

  @override
  void initState() {
    super.initState();
    _wanted = ref.read(settingsProvider).sessionSize;
    _custom = !goals.contains(_wanted);
    _recount();
  }

  /// The goal studied: the one asked for while there are signs enough,
  /// else every sign there is (as before: a goal of 20 with 6 signs left
  /// studies the 6). 0 when there is nothing to study.
  int get _goal => _available == 0 ? 0 : _wanted.clamp(1, _available);

  /// Counts the category's signs to study and picks [_goal] of them.
  void _recount() {
    final List<SignCard> from = widget.cards ?? ref.read(allCardsProvider);
    final pool = from.where((c) => _deck == null || c.deckId == _deck).length;
    _available = pool == 0 ? 0 : planFor(ref, cards: widget.cards, size: pool, deckId: _deck).length;
    _plan = _goal == 0 ? const [] : planFor(ref, cards: widget.cards, size: _goal, deckId: _deck);
  }

  void _setGoal(int n) {
    ref.read(settingsProvider.notifier).update((s) => s.copyWith(sessionSize: n));
    setState(() {
      _wanted = n;
      _custom = false;
      _recount();
    });
  }

  /// 직접 설정: the slider, starting at the goal studied now.
  void _openCustom() => setState(() {
        _wanted = _goal == 0 ? 1 : _goal;
        _custom = true;
        _recount();
      });

  /// The slider moved: the count and the signs follow at once; the goal is
  /// saved when the drag ends.
  void _slide(int n) => setState(() {
        _wanted = n;
        _recount();
      });

  void _setDeck(String? id) => setState(() {
        _deck = id;
        _recount();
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
    // The signs picked again now, as many as the goal: if they differ (the
    // signs changed while the sheet was open), say so instead of starting.
    final goal = _goal;
    final picked = goal == 0 ? const <SignCard>[] : planFor(ref, cards: widget.cards, size: goal, deckId: _deck);
    if (goal == 0 || picked.length != goal) {
      setState(_recount);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(context.t('The signs to study changed. Check the goal and try again.'))));
      return;
    }
    final minutes = ref.read(settingsProvider).goalMinutes;
    final navigator = Navigator.of(context);
    // Keep going later within the same signs: the difficulty's, the category's.
    final pool = widget.cards ?? (_deck == null ? null : ref.read(allCardsProvider));
    final scope = pool == null ? null : {for (final c in pool) if (_deck == null || c.deckId == _deck) c.id};
    if (!ref.read(sessionProvider.notifier).startWith(picked, goal: minutes > 0 ? Duration(minutes: minutes) : null, scope: scope)) return;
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
    final goal = _goal;
    // The slider shows for 직접 설정, and when no button fits (fewer than 5).
    final sliding = _custom || (goal > 0 && !goals.contains(goal));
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
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    // The sentence in the app's language, its number in lime.
                    child: Text.rich(
                      TextSpan(children: [
                        for (final (i, part) in context.t('Signs to study in this category: {n}', {'n': '\u0000'}).split('\u0000').indexed) ...[
                          if (i > 0) TextSpan(text: '$_available', style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w900)),
                          TextSpan(text: part),
                        ],
                      ]),
                      key: const ValueKey('plan-available'),
                      textAlign: TextAlign.right,
                      style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _GoalButtons(
                    key: const ValueKey('plan-goal'),
                    goals: goals,
                    available: _available,
                    selected: sliding ? custom : goal,
                    onGoal: _setGoal,
                    onCustom: _openCustom,
                  ),
                  if (goal > 0 && goal != _wanted && !_custom) ...[
                    const SizedBox(height: 6),
                    Text(
                      context.t('This category has {max} signs to study, so the goal is {n}.', {'max': _available, 'n': goal}),
                      key: const ValueKey('plan-goal-adjusted'),
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.primary),
                    ),
                  ],
                  // 직접 설정: a slider from 1 to the signs there are.
                  AnimatedSize(
                    duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 220),
                    curve: Curves.easeOut,
                    alignment: Alignment.topCenter,
                    child: sliding
                        ? Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: _GoalSlider(
                              value: goal,
                              max: _available,
                              onChanged: _slide,
                              onChangeEnd: (n) => ref.read(settingsProvider.notifier).update((x) => x.copyWith(sessionSize: n)),
                            ),
                          )
                        : const SizedBox(width: double.infinity),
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
                        ? Text(
                            context.t(_deck == null
                                ? 'Nothing to study right now.'
                                : 'No signs to study in this category right now. Choose another category.'),
                            key: const ValueKey('plan-none'),
                            style: theme.textTheme.bodyMedium)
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

/// The goal buttons: 5, 10, 15, 20, 30 and 직접 설정, round, the chosen one
/// lime. A goal larger than the signs there are is grey, locked and says
/// how many there are, before it is pressed.
class _GoalButtons extends StatelessWidget {
  const _GoalButtons({super.key, required this.goals, required this.available, required this.selected, required this.onGoal, required this.onCustom});

  final List<int> goals;
  final int available;

  /// The goal lit; -1 for 직접 설정.
  final int selected;
  final ValueChanged<int> onGoal;
  final VoidCallback onCustom;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final anyLocked = goals.any((g) => g > available);
    Widget button({required Key key, required String label, required bool on, required bool enabled, required VoidCallback onTap, String? note}) {
      final fg = on ? scheme.onPrimary : (enabled ? scheme.onSurface : scheme.onSurface.withValues(alpha: .38));
      return Column(mainAxisSize: MainAxisSize.min, children: [
        Semantics(
          button: true,
          selected: on,
          enabled: enabled,
          label: note == null ? label : '$label, $note',
          excludeSemantics: true,
          child: Material(
            key: key,
            color: on ? scheme.primary : (enabled ? Colors.transparent : scheme.onSurface.withValues(alpha: .05)),
            shape: StadiumBorder(
              side: BorderSide(
                color: on ? Colors.transparent : (enabled ? scheme.primary.withValues(alpha: .6) : scheme.onSurface.withValues(alpha: .12)),
                width: 1.4,
              ),
            ),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: enabled ? onTap : null,
              child: SizedBox(
                height: 46,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        if (on) ...[Icon(Icons.check_rounded, size: 18, color: fg), const SizedBox(width: 4)],
                        if (!enabled) ...[Icon(Icons.lock_rounded, size: 14, color: fg), const SizedBox(width: 3)],
                        Text(label, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800, color: fg)),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        // Under a locked goal, the most there is; room kept under the rest.
        if (anyLocked)
          SizedBox(
            height: 18,
            child: note == null
                ? null
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(note, style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
                  ),
          ),
      ]);
    }

    final cells = [
      for (final g in goals)
        button(
          key: ValueKey('plan-goal-$g'),
          label: context.t('{n}', {'n': g}),
          on: selected == g,
          enabled: g <= available,
          onTap: () => onGoal(g),
          note: g <= available ? null : context.t('Up to {n}', {'n': available}),
        ),
      button(
        key: const ValueKey('plan-goal-custom'),
        label: context.t('Custom'),
        on: selected == -1,
        enabled: available > 0,
        onTap: onCustom,
      ),
    ];
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final (i, c) in cells.indexed) ...[if (i > 0) const SizedBox(width: 6), Expanded(child: c)],
    ]);
  }
}

/// 직접 설정: the goal in large type over a lime slider from 1 to [max],
/// following the drag as it moves.
class _GoalSlider extends StatelessWidget {
  const _GoalSlider({required this.value, required this.max, required this.onChanged, required this.onChangeEnd});

  final int value;
  final int max;
  final ValueChanged<int> onChanged;
  final ValueChanged<int> onChangeEnd;

  /// Where the track starts and ends, in from each side: room for half the
  /// thumb, and for half of a mark's number at either end.
  static const inset = 16.0;

  /// A mark's box, centred on its value; no wider than twice [inset], so
  /// the first and last stay inside.
  static const _markWidth = 30.0;

  /// How far along the track [v] is: 0 at 1, 1 at [max].
  double fraction(int v) => max < 2 ? 0 : (v - 1) / (max - 1);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // Marks at 1, every 5 and the end, as long as they don't crowd.
    final marks = {1, for (var m = 5; m < max; m += 5) if (max - m >= 2) m, max}.toList()..sort();
    return Container(
      key: const ValueKey('plan-goal-slider'),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      decoration: BoxDecoration(
        color: scheme.onSurface.withValues(alpha: .04),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.onSurface.withValues(alpha: .08)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(alignment: WrapAlignment.spaceBetween, runSpacing: 2, children: [
          Text(context.t('Custom (drag to set the number)'), style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
          Text(context.t('You can set 1 to {n}.', {'n': max}), style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
        ]),
        const SizedBox(height: 6),
        Center(
          child: Text(
            context.t("Today's goal: {n}", {'n': value}),
            key: const ValueKey('plan-goal-value'),
            style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900, color: scheme.primary),
          ),
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 8,
            activeTrackColor: scheme.primary,
            inactiveTrackColor: scheme.onSurface.withValues(alpha: .12),
            thumbColor: scheme.primary,
            overlayColor: scheme.primary.withValues(alpha: .16),
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 12),
            activeTickMarkColor: Colors.transparent,
            inactiveTickMarkColor: Colors.transparent,
            // The track runs exactly from [_GoalSlider.inset] to the width
            // less it, so the marks below can stand where its values are.
            padding: EdgeInsets.zero,
            trackShape: const _InsetTrackShape(_GoalSlider.inset),
          ),
          child: Slider(
            key: const ValueKey('plan-goal-drag'),
            min: 1,
            // A slider needs room to move: with one sign it stays at 1.
            max: max < 2 ? 2 : max.toDouble(),
            divisions: max < 2 ? 1 : max - 1,
            value: value.toDouble(),
            semanticFormatterCallback: (v) => context.t("Today's goal: {n}", {'n': v.round()}),
            onChanged: max < 2 ? null : (v) => onChanged(v.round()),
            onChangeEnd: max < 2 ? null : (v) => onChangeEnd(v.round()),
          ),
        ),
        // The marks under the track, each where its value is on it:
        // (value - 1) / (max - 1) of the way from the track's start to its
        // end, the same ends the thumb moves between.
        LayoutBuilder(builder: (context, box) {
          final span = box.maxWidth - inset * 2;
          final style = theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant);
          return SizedBox(
            height: 24,
            child: Stack(clipBehavior: Clip.hardEdge, children: [
              for (final m in marks)
                Positioned(
                  key: ValueKey('plan-goal-mark-$m'),
                  left: inset + span * fraction(m) - _markWidth / 2,
                  width: _markWidth,
                  top: 0,
                  child: Column(children: [
                    Container(width: 1.5, height: 5, color: scheme.onSurface.withValues(alpha: .3)),
                    const SizedBox(height: 2),
                    Text('$m', textAlign: TextAlign.center, maxLines: 1, style: style),
                  ]),
                ),
            ]),
          );
        }),
      ]),
    );
  }
}

/// The goal slider's track: from [inset] to the width less [inset], whatever
/// the slider's own default padding, so the marks under it line up.
class _InsetTrackShape extends RoundedRectSliderTrackShape {
  const _InsetTrackShape(this.inset);

  final double inset;

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    final height = sliderTheme.trackHeight ?? 4;
    final top = offset.dy + (parentBox.size.height - height) / 2;
    return Rect.fromLTWH(offset.dx + inset, top, parentBox.size.width - inset * 2, height);
  }
}
