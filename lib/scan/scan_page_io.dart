import 'dart:io';
import 'dart:math';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/providers.dart';
import 'quality/capture_quality.dart';
import 'quality/frame_analyzer.dart';
import 'scan_controller.dart';
import 'sign_language.dart';
import 'translation_card.dart';

const _good = Color(0xFF22C55E), _warn = Color(0xFFFACC15), _bad = Color(0xFFEF4444);

Color _levelColor(GuidanceLevel l) => switch (l) {
      GuidanceLevel.good => _good,
      GuidanceLevel.warn => _warn,
      GuidanceLevel.bad => _bad,
    };

/// SCR-06: camera with live capture-quality guidance (FR-CAM-01~12).
class ScanPage extends StatefulWidget {
  const ScanPage({super.key});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> with WidgetsBindingObserver {
  final _scan = ScanController();
  Offset? _focusAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scan.addListener(_changed);
    _scan.start();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Release the camera in the background (FR-CAM-12).
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      Navigator.of(context).maybePop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scan.removeListener(_changed);
    _scan.dispose();
    super.dispose();
  }

  Future<void> _shoot() async {
    HapticFeedback.mediumImpact();
    final result = await _scan.capture();
    if (!mounted) return;
    if (result == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Couldn't take the photo. Try again.")));
      await _scan.resume();
      return;
    }
    if (result.mayBeBlurry) {
      final keep = await showModalBottomSheet<bool>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('The photo may be blurry', style: Theme.of(ctx).textTheme.titleLarge),
                const SizedBox(height: 6),
                const Text('Hold still and try again.'),
                const SizedBox(height: 16),
                FilledButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Retake')),
                TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Use photo')),
              ],
            ),
          ),
        ),
      );
      if (!mounted) return;
      if (keep != true) {
        await _scan.resume();
        return;
      }
    }
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ScanResultPage(result: result)));
    if (mounted) await _scan.resume();
  }

  @override
  Widget build(BuildContext context) {
    final c = _scan.camera;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: switch (_scan.status) {
            ScanStatus.denied => _Message(
                icon: Icons.no_photography_outlined,
                title: 'Camera access is off',
                body: 'Allow camera access in Settings to scan signs.',
              ),
            ScanStatus.noCamera => const _Message(
                icon: Icons.no_photography_outlined,
                title: 'No camera found',
                body: 'This device has no camera SignSwipe can use.',
              ),
            ScanStatus.error => _Message(
                icon: Icons.error_outline,
                title: "The camera didn't start",
                body: _scan.errorText ?? 'Try closing and opening the camera again.',
              ),
            _ when c == null || !c.value.isInitialized => const Center(child: CircularProgressIndicator()),
            _ => _cameraView(c),
          },
        ),
      ),
    );
  }

  Widget _cameraView(CameraController c) {
    final v = _scan.verdict;
    final issue = _scan.filter.shown ?? CaptureIssue.noSign;
    final confirm = _scan.filter.confirmation(DateTime.now());
    final level = confirm != null ? GuidanceLevel.good : issue.level;
    return Stack(
      children: [
        Positioned.fill(
          child: Center(
            child: CameraPreview(
              c,
              child: LayoutBuilder(builder: (context, box) {
                final g = guideBox(box.maxWidth, box.maxHeight);
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: _scan.focusPointSupported
                      ? (d) {
                          final p = Offset(d.localPosition.dx / box.maxWidth, d.localPosition.dy / box.maxHeight);
                          setState(() => _focusAt = d.localPosition);
                          _scan.focusAt(p);
                        }
                      : null,
                  child: Stack(children: [
                    Positioned(
                      left: g.left * box.maxWidth,
                      top: g.top * box.maxHeight,
                      width: g.width * box.maxWidth,
                      height: g.height * box.maxHeight,
                      child: CustomPaint(painter: _GuidePainter(_levelColor(issue.level))),
                    ),
                    if (v?.tilt != null)
                      Positioned(
                        left: box.maxWidth / 2 - 60,
                        top: g.centerY * box.maxHeight,
                        child: _Horizon(degrees: v!.tiltFromSensor ? -v.tilt! : v.tilt!),
                      ),
                    if (_focusAt != null)
                      Positioned(
                        left: _focusAt!.dx - 34,
                        top: _focusAt!.dy - 34,
                        child: _FocusRing(key: ValueKey(_focusAt)),
                      ),
                  ]),
                );
              }),
            ),
          ),
        ),
        // Top bar
        Positioned(
          left: 8,
          right: 8,
          top: 4,
          child: Row(children: [
            _RoundButton(icon: Icons.close, label: 'Close', onTap: () => Navigator.of(context).pop()),
            const Expanded(
              child: Text('Read a sign',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
            ),
            _scan.torchSupported
                ? _RoundButton(
                    icon: _scan.torchOn ? Icons.flashlight_on : Icons.flashlight_off,
                    label: 'Flash',
                    onTap: _scan.toggleTorch)
                : const SizedBox(width: 44),
          ]),
        ),
        // Guidance: one message at a time (FR-CAM-08)
        Positioned(
          left: 24,
          right: 24,
          bottom: 150,
          child: Center(
            child: Semantics(
              liveRegion: true,
              child: _GuidancePill(
                color: _levelColor(level),
                bad: level == GuidanceLevel.bad,
                title: confirm ?? issue.message,
                detail: confirm != null
                    ? null
                    : issue == CaptureIssue.good
                        ? [
                            '✓ In focus',
                            if ((_scan.layout?.glyphPx ?? 0) >= QualityThresholds.minGlyphPx) '✓ Text size is good',
                          ].join(' · ')
                        : issue.detail,
              ),
            ),
          ),
        ),
        // Shutter: always enabled (FR-CAM-09)
        Positioned(
          left: 0,
          right: 0,
          bottom: 32,
          child: Center(
            child: Semantics(
              button: true,
              label: 'Take photo',
              child: GestureDetector(
                onTap: _scan.busy ? null : _shoot,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 78,
                  height: 78,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white,
                    border: Border.all(
                        color: issue == CaptureIssue.good ? _good.withValues(alpha: .95) : _warn.withValues(alpha: .85),
                        width: 5,
                        strokeAlign: BorderSide.strokeAlignOutside),
                  ),
                  child: _scan.busy ? const Padding(padding: EdgeInsets.all(22), child: CircularProgressIndicator()) : null,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _GuidancePill extends StatelessWidget {
  const _GuidancePill({required this.color, required this.bad, required this.title, this.detail});

  final Color color;
  final bool bad;
  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      decoration: BoxDecoration(
        color: bad ? const Color(0xB87F1D1D) : const Color(0x9E000000),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 8),
          Flexible(
            child: Text(title,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
          ),
        ]),
        if (detail != null && detail!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(detail!,
                textAlign: TextAlign.center, style: const TextStyle(color: Color(0xE0FFFFFF), fontSize: 13)),
          ),
      ]),
    );
  }
}

class _GuidePainter extends CustomPainter {
  _GuidePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    const l = 28.0;
    final w = size.width, h = size.height;
    for (final c in [
      [Offset.zero, const Offset(l, 0), const Offset(0, l)],
      [Offset(w, 0), Offset(w - l, 0), const Offset(0, l) + Offset(w, 0)],
      [Offset(0, h), const Offset(l, 0) + Offset(0, h), Offset(0, h - l)],
      [Offset(w, h), Offset(w - l, h), Offset(w, h - l)],
    ]) {
      canvas.drawLine(c[0], c[1], p);
      canvas.drawLine(c[0], c[2], p);
    }
  }

  @override
  bool shouldRepaint(_GuidePainter old) => old.color != color;
}

/// FR-CAM-06: horizon guide, green when level.
class _Horizon extends StatelessWidget {
  const _Horizon({required this.degrees});

  final double degrees;

  @override
  Widget build(BuildContext context) {
    final level = degrees.abs() <= QualityThresholds.level;
    final color = level ? _good : Colors.white.withValues(alpha: .75);
    return Transform.rotate(
      angle: degrees * pi / 180,
      child: SizedBox(
        width: 120,
        height: 14,
        child: CustomPaint(painter: _HorizonPainter(color)),
      ),
    );
  }
}

class _HorizonPainter extends CustomPainter {
  _HorizonPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 2;
    canvas.drawLine(Offset(10, s.height / 2), Offset(s.width - 10, s.height / 2), p);
    canvas.drawLine(const Offset(2, 0), Offset(2, s.height), p);
    canvas.drawLine(Offset(s.width - 2, 0), Offset(s.width - 2, s.height), p);
  }

  @override
  bool shouldRepaint(_HorizonPainter old) => old.color != color;
}

class _FocusRing extends StatelessWidget {
  const _FocusRing({super.key});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 1.3, end: 1),
      duration: const Duration(milliseconds: 250),
      builder: (context, s, child) => Transform.scale(scale: s, child: child),
      child: IgnorePointer(
        child: Container(
          width: 68,
          height: 68,
          decoration: BoxDecoration(
            border: Border.all(color: const Color(0xFFFFD54F), width: 2),
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: label,
      onPressed: onTap,
      style: IconButton.styleFrom(backgroundColor: const Color(0x73000000), foregroundColor: Colors.white),
      icon: Icon(icon),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.title, required this.body});

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      Positioned(
        left: 8,
        top: 4,
        child: _RoundButton(icon: Icons.close, label: 'Close', onTap: () => Navigator.of(context).pop()),
      ),
      Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, color: Colors.white70, size: 56),
            const SizedBox(height: 12),
            Text(title,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(body, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
          ]),
        ),
      ),
    ]);
  }
}

/// SCR-07-1 (phone app): the whole photo with the recognized lines, in any
/// language, each translated into the app language (FR-OCR-12).
/// The photo is shown in full (contain), never cropped (UI spec §2.5).
class ScanResultPage extends ConsumerStatefulWidget {
  const ScanResultPage({super.key, required this.result});

  final CaptureResult result;

  @override
  ConsumerState<ScanResultPage> createState() => _ScanResultPageState();
}

class _ScanResultPageState extends ConsumerState<ScanResultPage> {
  late final Set<int> _selected = {
    if (widget.result.lines.isNotEmpty)
      () {
        // Largest line first, as the most likely sign name.
        var best = 0;
        for (var i = 1; i < widget.result.lines.length; i++) {
          if (widget.result.lines[i].box.area > widget.result.lines[best].box.area) best = i;
        }
        return best;
      }(),
  };

  /// Languages the user corrected, by line index.
  final _langFix = <int, String>{};

  String? _langOf(int i) => _langFix[i] ?? widget.result.lines[i].lang;

  /// Selected lines in reading order, joined per language.
  List<_Group> get _groups {
    final picked = _selected.toList()
      ..sort((a, b) {
        final x = widget.result.lines[a].box, y = widget.result.lines[b].box;
        return x.top != y.top ? x.top.compareTo(y.top) : x.left.compareTo(y.left);
      });
    final groups = <_Group>[];
    for (final i in picked) {
      final lang = _langOf(i);
      final l = widget.result.lines[i];
      final same = groups.where((g) => g.lang == lang).firstOrNull;
      if (same != null) {
        same.lines.add(i);
        same.text = '${same.text} ${l.text}';
      } else {
        groups.add(_Group(lang, l.text, [i], guessed: l.langGuessed && !_langFix.containsKey(i)));
      }
    }
    return groups;
  }

  void _toggle(int i) => setState(() => _selected.contains(i) ? _selected.remove(i) : _selected.add(i));

  @override
  Widget build(BuildContext context) {
    final r = widget.result;
    final theme = Theme.of(context);
    final target = targetLanguageFor(ref.watch(settingsProvider.select((s) => s.uiLanguage)));
    return Scaffold(
      appBar: AppBar(title: const Text('Select the text')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              height: 360,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: const Color(0xFF111111), borderRadius: BorderRadius.circular(16)),
              child: LayoutBuilder(builder: (context, box) {
                final s = min(box.maxWidth / r.size.width, box.maxHeight / r.size.height);
                final w = r.size.width * s, h = r.size.height * s;
                return Center(
                  child: SizedBox(
                    width: w,
                    height: h,
                    child: Stack(children: [
                      Positioned.fill(child: Image.file(File(r.path), fit: BoxFit.contain)),
                      for (var i = 0; i < r.lines.length; i++)
                        Positioned(
                          left: r.lines[i].box.left * w - 3,
                          top: r.lines[i].box.top * h - 3,
                          width: r.lines[i].box.width * w + 6,
                          height: r.lines[i].box.height * h + 6,
                          child: GestureDetector(
                            onTap: () => _toggle(i),
                            child: Container(
                              decoration: BoxDecoration(
                                color: _selected.contains(i) ? theme.colorScheme.primary.withValues(alpha: .28) : null,
                                border: Border.all(
                                    color: _selected.contains(i) ? theme.colorScheme.primary : Colors.white70,
                                    width: _selected.contains(i) ? 3 : 1.5),
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                          ),
                        ),
                    ]),
                  ),
                );
              }),
            ),
            const SizedBox(height: 16),
            if (r.lines.isEmpty) ...[
              Text("We couldn't find any text", style: theme.textTheme.titleMedium),
              const SizedBox(height: 6),
              const Text('• Move closer\n• Face the sign straight on\n• Make sure it\'s well lit'),
              const SizedBox(height: 16),
              FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Try again')),
            ] else ...[
              Text('Tap the text you want to read', style: theme.textTheme.bodyMedium),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (var i = 0; i < r.lines.length; i++)
                  FilterChip(
                    label: Text(r.lines[i].text),
                    selected: _selected.contains(i),
                    onSelected: (_) => _toggle(i),
                  ),
              ]),
              const SizedBox(height: 20),
              for (final g in _groups) ...[
                TranslationCard(
                  key: ValueKey('${g.lang}|${g.text}|$target'),
                  text: g.text,
                  from: g.lang,
                  to: target,
                  guessed: g.guessed,
                  onLanguage: (code) => setState(() {
                    for (final i in g.lines) {
                      _langFix[i] = code;
                    }
                  }),
                ),
                const SizedBox(height: 12),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _Group {
  _Group(this.lang, this.text, this.lines, {this.guessed = false});

  final String? lang;
  String text;
  final List<int> lines;
  final bool guessed;
}
