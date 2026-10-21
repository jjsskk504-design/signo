import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/strings.dart';
import '../../state/providers.dart';
import '../widgets/signo_mark.dart';

/// Whether the brand screen shows at launch (tests turn it off).
final brandSplashEnabledProvider = Provider<bool>((ref) => true);

/// Signo's brand screen, right after the system splash: the same deep green
/// and the mark in the same place, then the name, its line and a short lime
/// rule. Only a faint green light behind; nothing moves.
class BrandSplash extends StatelessWidget {
  const BrandSplash({super.key});

  static const background = Color(0xFF08110D);
  static const backgroundKey = ValueKey('brand-splash-background');

  /// The mark's tile, as large as on the system splash (140 dp, centred).
  static const markSize = 140.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: background,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: ColoredBox(
        key: backgroundKey,
        color: background,
        child: Stack(fit: StackFit.expand, children: [
          // A faint green light behind the mark.
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(radius: .7, colors: [Color(0x1A3BD16F), Color(0x00000000)]),
            ),
          ),
          const Center(child: SignoMark(size: markSize)),
          Align(
            child: Transform.translate(
              offset: const Offset(0, markSize / 2 + 70),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text.rich(
                  TextSpan(
                    style: theme.textTheme.headlineMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w900, letterSpacing: -.5),
                    children: const [TextSpan(text: 'Sign'), TextSpan(text: 'o', style: TextStyle(color: SignoMark.lime))],
                  ),
                  semanticsLabel: 'Signo',
                ),
                const SizedBox(height: 8),
                Text(context.t('Read the signs of the world'), style: theme.textTheme.titleMedium?.copyWith(color: const Color(0xFFB7C2BB))),
                const SizedBox(height: 18),
                Container(width: 46, height: 4, decoration: BoxDecoration(color: SignoMark.lime, borderRadius: BorderRadius.circular(2))),
              ]),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: MediaQuery.paddingOf(context).bottom + 28,
            child: Text('SIGN RECOGNITION',
                textAlign: TextAlign.center,
                style: theme.textTheme.labelMedium?.copyWith(color: const Color(0xFF6F7D74), letterSpacing: 1.2)),
          ),
        ]),
      ),
    );
  }
}

/// Lays [BrandSplash] over the app at launch and fades it out as soon as
/// the signs are loaded, after a short beat for the name to be seen; it
/// never holds home back longer than that.
class BrandSplashGate extends ConsumerStatefulWidget {
  const BrandSplashGate({super.key, required this.child});

  final Widget child;

  /// The least time the brand screen shows, so it doesn't just flash.
  static const minShown = Duration(milliseconds: 500);
  static const fade = Duration(milliseconds: 300);

  @override
  ConsumerState<BrandSplashGate> createState() => _BrandSplashGateState();
}

class _BrandSplashGateState extends ConsumerState<BrandSplashGate> {
  bool _beatDone = false;
  bool _hiding = false;
  bool _gone = false;
  Timer? _beat;

  @override
  void initState() {
    super.initState();
    _gone = !ref.read(brandSplashEnabledProvider);
    if (!_gone) _beat = Timer(BrandSplashGate.minShown, () => setState(() => _beatDone = true));
  }

  @override
  void dispose() {
    _beat?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_gone) return widget.child;
    final ready = !ref.watch(decksProvider).isLoading;
    if (ready && _beatDone && !_hiding) _hiding = true;
    return Stack(children: [
      widget.child,
      Positioned.fill(
        child: IgnorePointer(
          ignoring: _hiding,
          child: AnimatedOpacity(
            opacity: _hiding ? 0 : 1,
            duration: BrandSplashGate.fade,
            curve: Curves.easeOut,
            onEnd: () => setState(() => _gone = true),
            child: const BrandSplash(),
          ),
        ),
      ),
    ]);
  }
}
