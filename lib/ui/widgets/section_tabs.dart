import 'package:flutter/material.dart';

import '../../l10n/strings.dart';
import '../theme.dart';

/// The two sides of studying, side by side at the top of both pages:
/// 학습 and 커뮤니티 in a dark pill, the open one filled lime.
class SectionTabs extends StatelessWidget {
  const SectionTabs({super.key, required this.community, required this.onSelect});

  /// Whether the community is the open side (else study).
  final bool community;

  /// Called with true for the community, false for study.
  final ValueChanged<bool> onSelect;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    Widget side(bool isCommunity, String label) {
      final on = isCommunity == community;
      return Semantics(
        selected: on,
        button: true,
        child: InkWell(
          key: ValueKey(isCommunity ? 'section-community' : 'section-study'),
          borderRadius: BorderRadius.circular(99),
          onTap: on ? null : () => onSelect(isCommunity),
          child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 18),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? (dark ? AppTheme.lime : scheme.primary) : Colors.transparent,
              borderRadius: BorderRadius.circular(99),
              boxShadow: on && dark ? [BoxShadow(color: AppTheme.lime.withValues(alpha: .3), blurRadius: 12)] : null,
            ),
            child: Text(
              context.t(label),
              maxLines: 1,
              style: TextStyle(
                fontSize: 15,
                fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                color: on ? (dark ? AppTheme.onLime : scheme.onPrimary) : scheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF151C17) : scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: scheme.onSurface.withValues(alpha: .1)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [side(false, 'Study'), side(true, 'Community')]),
    );
  }
}

/// The top row of the study and community pages: the page's name, the
/// study / community tabs and the page's own buttons, one layout for both.
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, required this.community, required this.onSelect, this.actions = const []});

  final String title;
  final bool community;
  final ValueChanged<bool> onSelect;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tabs = SectionTabs(community: community, onSelect: onSelect);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
      // The name on the left, the tabs in the middle, the buttons on the
      // right. On a phone the open tab already names the page, so the name
      // gives way, and the tabs shrink rather than run off the edge.
      child: LayoutBuilder(
        builder: (context, box) => Row(children: [
          if (box.maxWidth >= 520) ...[
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Semantics(header: true, child: Text(title, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900, letterSpacing: -.5))),
              ),
            ),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: tabs),
            Expanded(child: Row(mainAxisAlignment: MainAxisAlignment.end, children: actions)),
          ] else ...[
            Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: tabs)),
            const SizedBox(width: 8),
            Row(mainAxisSize: MainAxisSize.min, children: actions),
          ],
        ]),
      ),
    );
  }
}

/// A round header button: an icon on dark glass with a faint edge.
class HeaderButton extends StatelessWidget {
  const HeaderButton({super.key, required this.icon, required this.tooltip, required this.onPressed});

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: tooltip,
      style: IconButton.styleFrom(
        minimumSize: const Size.square(44),
        backgroundColor: scheme.onSurface.withValues(alpha: .04),
        side: BorderSide(color: scheme.onSurface.withValues(alpha: .12)),
      ),
      icon: Icon(icon, size: 24),
      onPressed: onPressed,
    );
  }
}
