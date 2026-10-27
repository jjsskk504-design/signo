import 'dart:io';
import 'dart:math';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import '../l10n/strings.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart' show Geolocator;
import 'package:image_picker/image_picker.dart';

import '../data/my_signs_repository.dart';
import '../domain/romanizer.dart';
import '../models/sign_card.dart';
import '../models/sign_photo.dart';
import '../state/providers.dart';
import '../ui/widgets/photo_image.dart' show keepLocalFile;
import '../ui/widgets/sign_editor_sheet.dart';
import 'area_callout.dart';
import 'camera_lifecycle.dart';
import '../models/word_entry.dart';
import '../state/wordbook.dart';
import '../ui/screens/community/login_page.dart';
import '../ui/screens/community/new_post_page.dart';
import '../ui/theme.dart';
import '../ui/widgets/photo_quality_sheet.dart';
import 'quality/capture_quality.dart';
import 'quality/photo_quality.dart';
import 'quality/frame_analyzer.dart';
import 'photo_explorer.dart';
import 'region.dart';
import 'sign_ai.dart';
import 'sign_reader.dart';
import 'scan_controller.dart';
import 'sign_language.dart';
import 'translation_card.dart';

const _good = AppTheme.lime, _warn = Color(0xFFFACC15), _bad = Color(0xFFEF4444);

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
    // Release the camera in the background and take it again on return
    // (FR-CAM-12), keeping the screen open through the permission prompt
    // and the photo picker.
    final starting = _scan.status == ScanStatus.starting && !_scan.released;
    switch (cameraActionFor(state, holding: _scan.camera != null, starting: starting)) {
      case CameraAction.release:
        _scan.release();
      case CameraAction.restart:
        if (_scan.released) _scan.start();
      case CameraAction.none:
        break;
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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.t("Couldn't take the photo. Try again."))));
      await _scan.resume();
      return;
    }
    if (!await _qualityOk(result, retakeLabel: 'Retake')) {
      if (mounted) await _scan.resume();
      return;
    }
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ScanResultPage(result: result, readRegion: (box) => _scan.readRegion(result.path, box))));
    if (mounted) await _scan.resume();
  }

  /// Checks the photo's sharpness, brightness, letter size and whether any
  /// text was read; when something is off, explains it and lets the user
  /// retake or go on. True to go on.
  Future<bool> _qualityOk(CaptureResult result, {required String retakeLabel}) async {
    PhotoQualityReport? report;
    try {
      report = await PhotoQuality.check(
        await File(result.path).readAsBytes(),
        textBoxes: [for (final l in result.lines) l.box],
        photoSize: result.size,
      );
    } catch (e) {
      debugPrint('Photo check failed: $e');
    }
    final issues = [
      ...?report?.issues,
      // The gyroscope saw the phone move at the moment of the shot.
      if (result.mayBeBlurry && !(report?.issues.contains(PhotoIssue.blurry) ?? false)) PhotoIssue.blurry,
    ]..sort((a, b) => a.index.compareTo(b.index));
    if (issues.isEmpty || !mounted) return true;
    return showPhotoQualitySheet(context, issues, retakeLabel: retakeLabel);
  }

  /// Opens a photo from the gallery and reads it like a capture.
  Future<void> _pick() async {
    final XFile? file;
    try {
      file = await ImagePicker().pickImage(source: ImageSource.gallery);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.t("Couldn't open the photo."))));
      }
      return;
    }
    if (file == null || !mounted) return;
    final result = await _scan.readFile(file.path);
    if (!mounted) return;
    if (result == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.t("Couldn't open the photo."))));
      return;
    }
    if (!await _qualityOk(result, retakeLabel: 'Choose another photo') || !mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ScanResultPage(result: result, readRegion: (box) => _scan.readRegion(result.path, box))));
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
                title: context.t('Camera access is off'),
                body: context.t('Allow camera access in Settings to scan signs.'),
                // The app's page in Settings; back from it, the camera starts
                // again by itself (see didChangeAppLifecycleState).
                action: Column(mainAxisSize: MainAxisSize.min, children: [
                  FilledButton.icon(
                    key: const ValueKey('scan-open-settings'),
                    onPressed: Geolocator.openAppSettings,
                    icon: const Icon(Icons.settings_outlined),
                    label: Text(context.t('Open Settings')),
                  ),
                  const SizedBox(height: 10),
                  _galleryAction(),
                ]),
              ),
            ScanStatus.noCamera => _Message(
                icon: Icons.no_photography_outlined,
                title: context.t('No camera found'),
                body: context.t('This device has no camera Signo can use.'),
                action: _galleryAction(),
              ),
            ScanStatus.error => _Message(
                icon: Icons.error_outline,
                title: context.t("The camera didn't start"),
                body: _scan.errorText ?? context.t('Try closing and opening the camera again.'),
                action: _galleryAction(),
              ),
            _ when c == null || !c.value.isInitialized => const Center(child: CircularProgressIndicator()),
            _ => _cameraView(c),
          },
        ),
      ),
    );
  }

  Widget _galleryAction() => FilledButton.tonalIcon(
        onPressed: _scan.busy ? null : _pick,
        icon: const Icon(Icons.photo_library_outlined),
        label: Text(context.t('Choose a photo')),
      );

  /// The zoom choices the camera allows: wide (below 1x) when it has it,
  /// 1x and 2x.
  List<double> get _zooms => [
        if (_scan.minZoom < .95) _scan.minZoom,
        1.0.clamp(_scan.minZoom, _scan.maxZoom),
        if (_scan.maxZoom >= 2) 2.0,
      ];

  Widget _cameraView(CameraController c) {
    final v = _scan.verdict;
    final issue = _scan.filter.shown ?? CaptureIssue.noSign;
    final confirm = _scan.filter.confirmation(DateTime.now());
    final level = confirm != null ? GuidanceLevel.good : issue.level;
    final zooms = _zooms;
    // The preview at the camera's own shape, cropped to fill a rounded frame.
    final preview = SizedBox(
      width: 300,
      height: 300 * c.value.aspectRatio,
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
    );
    return Column(children: [
      // Close and the flash.
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
        child: Row(children: [
          _RoundButton(icon: Icons.close_rounded, label: context.t('Close'), onTap: () => Navigator.of(context).pop()),
          const Spacer(),
          _scan.torchSupported
              ? _RoundButton(
                  icon: _scan.torchOn ? Icons.flash_on_rounded : Icons.flash_off_rounded,
                  label: context.t('Flash'),
                  onTap: _scan.toggleTorch)
              : const SizedBox(width: 48),
        ]),
      ),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(26),
            child: Stack(fit: StackFit.expand, children: [
              const ColoredBox(color: Color(0xFF111412)),
              FittedBox(fit: BoxFit.cover, clipBehavior: Clip.hardEdge, child: preview),
              // Guidance: one message at a time (FR-CAM-08), at the top.
              Positioned(
                left: 16,
                right: 16,
                top: 14,
                child: Center(
                  child: Semantics(
                    liveRegion: true,
                    child: _GuidancePill(
                      color: _levelColor(level),
                      bad: level == GuidanceLevel.bad,
                      title: context.t(confirm ?? issue.message),
                      detail: confirm != null
                          ? null
                          : issue == CaptureIssue.good
                              ? [
                                  context.t('✓ In focus'),
                                  if ((_scan.layout?.glyphPx ?? 0) >= QualityThresholds.minGlyphPx) context.t('✓ Text size is good'),
                                ].join(' · ')
                              : (issue.detail == null ? null : context.t(issue.detail!)),
                    ),
                  ),
                ),
              ),
              if (zooms.length > 1)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 14,
                  child: Center(child: _ZoomPicker(levels: zooms, current: _scan.zoom, onPick: _scan.setZoom)),
                ),
            ]),
          ),
        ),
      ),
      // A photo from the gallery, the shutter, and the other camera.
      Padding(
        padding: const EdgeInsets.fromLTRB(32, 18, 32, 22),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          _RoundButton(icon: Icons.photo_library_outlined, label: context.t('Choose a photo'), onTap: _scan.busy ? () {} : _pick, size: 52),
          // Shutter: always enabled (FR-CAM-09)
          Semantics(
            button: true,
            label: context.t('Take photo'),
            child: GestureDetector(
              onTap: _scan.busy ? null : _shoot,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 84,
                height: 84,
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: issue == CaptureIssue.good ? _good : _warn.withValues(alpha: .85), width: 4),
                ),
                child: DecoratedBox(
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
                  child: _scan.busy ? const Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()) : null,
                ),
              ),
            ),
          ),
          _scan.canSwitch
              ? _RoundButton(icon: Icons.cameraswitch_outlined, label: context.t('Switch camera'), onTap: _scan.switchCamera, size: 52)
              : const SizedBox(width: 52),
        ]),
      ),
    ]);
  }
}

/// The zoom choices in a dark pill; the one in use reads "1x".
class _ZoomPicker extends StatelessWidget {
  const _ZoomPicker({required this.levels, required this.current, required this.onPick});

  final List<double> levels;
  final double current;
  final ValueChanged<double> onPick;

  static String _label(double z) => z == z.roundToDouble() ? '${z.round()}' : z.toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: ShapeDecoration(color: Colors.black.withValues(alpha: .55), shape: const StadiumBorder()),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (final z in levels)
          Semantics(
            button: true,
            selected: (z - current).abs() < .05,
            label: '${_label(z)}x',
            child: GestureDetector(
              onTap: () => onPick(z),
              child: Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: (z - current).abs() < .05 ? Colors.white.withValues(alpha: .18) : Colors.transparent,
                ),
                child: ExcludeSemantics(
                  child: Text(
                    (z - current).abs() < .05 ? '${_label(z)}x' : _label(z),
                    style: TextStyle(
                      color: (z - current).abs() < .05 ? AppTheme.lime : Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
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
  const _RoundButton({required this.icon, required this.label, required this.onTap, this.size = 44});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: IconButton(
        tooltip: label,
        onPressed: onTap,
        style: IconButton.styleFrom(
          backgroundColor: const Color(0xFF1A1E1B),
          foregroundColor: Colors.white,
          side: BorderSide(color: Colors.white.withValues(alpha: .12)),
        ),
        icon: Icon(icon),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.title, required this.body, this.action});

  final IconData icon;
  final String title;
  final String body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      Positioned(
        left: 8,
        top: 4,
        child: _RoundButton(icon: Icons.close, label: context.t('Close'), onTap: () => Navigator.of(context).pop()),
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
            if (action != null) ...[const SizedBox(height: 20), action!],
          ]),
        ),
      ),
    ]);
  }
}

/// SCR-07-1 (phone app): photo analysis of a captured or chosen photo. Every
/// line ML Kit found can be tapped on the photo; the tapped line is outlined,
/// zoomed to and translated into the app language next to it, with details
/// below (FR-OCR-12, FR-OCR-13). Korean
/// areas can be saved to My Signs (FR-OCR-10). The photo is shown whole at
/// first and can be zoomed and moved freely (§2.5).
class ScanResultPage extends ConsumerStatefulWidget {
  const ScanResultPage({super.key, required this.result, required this.readRegion});

  final CaptureResult result;

  /// Reads only the area dragged out (0–1 of the photo).
  final Future<List<RecognizedLine>> Function(NRect box) readRegion;

  @override
  ConsumerState<ScanResultPage> createState() => _ScanResultPageState();
}

class _ScanResultPageState extends ConsumerState<ScanResultPage> {
  /// Languages the user corrected, by line index.
  final _langFix = <int, String>{};

  /// Finished translations, by line index, to prefill the meaning.
  final _translations = <int, String>{};

  /// Lines already saved to My Signs.
  final _saved = <int>{};

  /// The photo copied into the app's documents, once something is saved.
  SignPhoto? _kept;

  /// The text read in each area dragged out (its box), newest last.
  final _found = <RecognizedLine>[];

  /// The sign analysis's reading of each area it read, by index.
  final _ai = <int, SignReading>{};

  /// Why Gemini did not read the areas read on the device instead (no
  /// server, no key), told with them.
  String? _noAnalysis;

  /// Reads only [box]: its lines in reading order, as one text, in the
  /// language most of it is in.
  Future<int?> _readRegion(NRect box) async {
    // The sign analysis (Gemini, on the server) when there is one.
    final ui = ref.read(settingsProvider).uiLanguage;
    final reading = await readSelectedArea(
      photo: () => File(widget.result.path).readAsBytes(),
      box: box,
      ai: ref.read(signAiProvider),
      lang: meaningLanguageFor(targetLanguageFor(ui)),
      explainIn: ui,
      noAnalysis: (why) => _noAnalysis = why,
    );
    if (reading != null) {
      setState(() {
        _found.add(RecognizedLine(reading.text, box, lang: readingLanguage(reading)));
        final i = _found.length - 1;
        _ai[i] = reading;
        _translations[i] = reading.meaning;
      });
      return _found.length - 1;
    }
    final lines = await widget.readRegion(box);
    if (lines.isEmpty) return null;
    final order = readingOrder([for (var i = 0; i < lines.length; i++) i], [for (final l in lines) l.box]);
    final langs = <String?, int>{};
    for (final l in lines) {
      langs[l.lang] = (langs[l.lang] ?? 0) + l.text.length;
    }
    final lang = langs.entries.reduce((a, b) => b.value > a.value ? b : a).key;
    setState(() => _found.add(RecognizedLine(
          order.map((i) => lines[i].text).join(' '),
          box,
          lang: lang,
          langGuessed: lines.every((l) => l.langGuessed),
        )));
    return _found.length - 1;
  }

  /// Copies the capture out of the cache so the card keeps its photo, with
  /// every line found in it for later photo analysis.
  Future<SignPhoto?> _keepPhoto() async {
    if (_kept != null) return _kept;
    final r = widget.result;
    try {
      final key = 'my-photo-${DateTime.now().millisecondsSinceEpoch}';
      final file = await keepLocalFile(r.path, '$key.jpg');
      return _kept = SignPhoto(
        key: key,
        file: file,
        width: r.size.width.round(),
        height: r.size.height.round(),
        areas: [
          for (var i = 0; i < _found.length; i++)
            PhotoAreaInfo(box: _found[i].box, text: _found[i].text, lang: _langFix[i] ?? _found[i].lang),
        ],
      );
    } catch (e) {
      debugPrint('Could not keep the photo: $e');
      return null;
    }
  }

  /// Saves line [i] to the word book with the photo (kept in the app's
  /// files) and the box around the text.
  Future<void> _saveWord(int i) async {
    final line = _found[i];
    final id = 'scan:${widget.result.path}:${line.text}';
    final words = ref.read(wordbookProvider.notifier);
    if (words.contains(id)) {
      words.remove(id);
      _snack('Removed from my word book');
      return;
    }
    final photo = await _keepPhoto();
    if (!mounted) return;
    words.save(WordEntry(
      id: id,
      text: line.text,
      meaning: _translations[i] ?? '',
      savedAt: DateTime.now(),
      photo: photo,
      box: line.box,
    ));
    _snack('Saved to my word book');
  }

  /// Opens the community share page with this photo and line.
  Future<void> _share(int i) async {
    if (!await ensureSignedIn(context, ref) || !mounted) return;
    final bytes = await File(widget.result.path).readAsBytes();
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => NewPostPage(photo: bytes, text: _found[i].text, meaning: _translations[i]),
    ));
  }

  void _snack(String key) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(duration: const Duration(seconds: 2), content: Text(context.t(key))));

  Future<void> _save(int i, String target) async {
    final line = _found[i];
    final draft = await showSignEditor(context, korean: line.text, meaning: _translations[i] ?? '');
    if (draft == null || !mounted) return;
    if (ref.read(mySignsProvider.notifier).hasText(draft.korean)) {
      setState(() => _saved.add(i));
      _snack('Already in My Signs');
      return;
    }
    final photo = await _keepPhoto();
    final now = DateTime.now();
    final card = SignCard(
      id: 'my-${now.microsecondsSinceEpoch}',
      deckId: MySignsRepository.deckId,
      textKo: draft.korean,
      romanization: const Romanizer().romanize(draft.korean),
      meaning: {if (draft.meaning.isNotEmpty) target: draft.meaning},
      photo: photo?.key,
    );
    ref.read(mySignsProvider.notifier).add(MySign(card: card, photo: photo, created: now));
    setState(() => _saved.add(i));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(context.t('Saved “{text}” to My Signs', {'text': draft.korean}))));
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.result;
    final theme = Theme.of(context);
    final target = targetLanguageFor(ref.watch(settingsProvider.select((s) => s.uiLanguage)));
    final photo = Image.file(File(r.path), fit: BoxFit.fill);
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(context.t('Photo analysis')),
          Text(context.t('Drag over the text you want to analyze.'), style: theme.textTheme.bodySmall),
        ]),
      ),
      body: PhotoExplorer(
              image: photo,
              imageSize: r.size,
              areas: [for (final l in _found) PhotoArea(l.text, l.box)],
              onRegion: _readRegion,
              calloutBuilder: (context, i) {
                final line = _found[i];
                final lang = _langFix[i] ?? line.lang;
                return AreaCallout(
                  text: line.text,
                  lang: lang,
                  target: target,
                  translation: _translations[i],
                  english: _ai[i]?.meaning,
                  said: _ai[i] == null ? null : readingSaid(_ai[i]!),
                  pending: context.t('See the translation below.'),
                  note: _ai[i] != null
                      ? (_ai[i]!.explanation.isEmpty ? null : _ai[i]!.explanation)
                      : lang == 'ko'
                          ? AreaCallout.tipFor(line.text, ref.watch(allCardsProvider), target)
                          : null,
                );
              },
              areaBuilder: (context, i) {
                final line = _found[i];
                final lang = _langFix[i] ?? line.lang;
                final ai = _ai[i];
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (ai != null) ...[AiReadingNote(reading: ai), const SizedBox(height: 10), SignQuiz(reading: ai)]
                  // Not Gemini's reading: the device's own, said as such.
                  else ...[DeviceOcrNote(why: _noAnalysis), const SizedBox(height: 8)],
                  if (ai == null) TranslationCard(
                    key: ValueKey('$i|$lang|$target'),
                    text: line.text,
                    from: lang,
                    to: target,
                    guessed: line.langGuessed && !_langFix.containsKey(i),
                    showText: false,
                    onLanguage: (code) => setState(() {
                      _langFix[i] = code;
                      _translations.remove(i);
                    }),
                    onTranslated: (t) => setState(() => _translations[i] = t),
                  ),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: Icon(
                          ref.watch(wordbookProvider.select((l) => l.any((e) => e.id == 'scan:${r.path}:${line.text}')))
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          color: const Color(0xFFF5B400),
                        ),
                        label: FittedBox(child: Text(context.t('Word book'))),
                        onPressed: () => _saveWord(i),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.groups_outlined),
                        label: FittedBox(child: Text(context.t('Share'))),
                        onPressed: () => _share(i),
                      ),
                    ),
                  ]),
                  if (lang == 'ko') ...[
                    const SizedBox(height: 8),
                    _saved.contains(i) || ref.watch(mySignsProvider).any((s) => s.card.textKo == line.text.trim())
                        ? OutlinedButton(onPressed: null, child: Text(context.t('Saved to My Signs ✓')))
                        : FilledButton.icon(
                            icon: const Icon(Icons.bookmark_add_outlined),
                            label: Text(context.t('Save to My Signs')),
                            onPressed: () => _save(i, target),
                          ),
                  ],
                ]);
              },
            ),
    );
  }
}
