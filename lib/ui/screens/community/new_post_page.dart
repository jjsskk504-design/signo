import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../community/community_api.dart';
import '../../../community/community_state.dart';
import '../../../community/photo_privacy.dart';
import '../../../community/region_locator.dart';
import '../../../l10n/strings.dart';
import '../../../scan/quality/photo_quality.dart';
import '../../widgets/photo_quality_sheet.dart';

/// Shares a sign photo: pick it, check it, read the privacy notes, type
/// the text and its meaning, optionally tag a region, then upload. The
/// photo is re-encoded on the phone so it carries no location or other
/// metadata, and the server strips it again.
class NewPostPage extends ConsumerStatefulWidget {
  const NewPostPage({super.key, this.photo, this.text, this.meaning});

  /// A photo to start with (from the camera result page).
  final Uint8List? photo;
  final String? text;
  final String? meaning;

  @override
  ConsumerState<NewPostPage> createState() => _NewPostPageState();
}

class _NewPostPageState extends ConsumerState<NewPostPage> {
  Uint8List? _clean;
  bool _hadLocation = false;
  bool _preparing = false;
  bool _checked = false;
  bool _uploading = false;
  String? _region;
  bool _locating = false;
  late final _text = TextEditingController(text: widget.text ?? '');
  late final _meaning = TextEditingController(text: widget.meaning ?? '');

  @override
  void initState() {
    super.initState();
    final p = widget.photo;
    if (p != null) WidgetsBinding.instance.addPostFrameCallback((_) => _usePhoto(p, check: false));
  }

  @override
  void dispose() {
    _text.dispose();
    _meaning.dispose();
    super.dispose();
  }

  void _say(String key) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(context.t(key))));

  Future<void> _pick(ImageSource source) async {
    final XFile? f;
    try {
      f = await ImagePicker().pickImage(source: source);
    } catch (_) {
      if (mounted) _say("Couldn't open the photo.");
      return;
    }
    if (f == null || !mounted) return;
    await _usePhoto(await f.readAsBytes());
  }

  Future<void> _usePhoto(Uint8List bytes, {bool check = true}) async {
    setState(() => _preparing = true);
    try {
      if (check) {
        final report = await PhotoQuality.check(bytes);
        if (!mounted) return;
        if (!report.ok &&
            !await showPhotoQualitySheet(context, report.issues, retakeLabel: 'Choose another photo', continueLabel: 'Use this photo')) {
          return;
        }
      }
      final hadLocation = hasLocation(bytes);
      final clean = await compute(cleanPhoto, bytes);
      if (!mounted) return;
      setState(() {
        _clean = clean;
        _hadLocation = hadLocation;
        _checked = false;
      });
    } catch (e) {
      debugPrint('Could not prepare the photo: $e');
      if (mounted) _say("Couldn't open the photo.");
    } finally {
      if (mounted) setState(() => _preparing = false);
    }
  }

  Future<void> _locate() async {
    final agree = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.t('Use your location?')),
        content: Text(ctx.t(
            'Your location is used once, on this phone, only to pick your region (such as 서울). Only the region name is posted; your exact position is never saved or sent.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.t('Choose myself'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.t('Find my region'))),
        ],
      ),
    );
    if (agree != true || !mounted) return;
    setState(() => _locating = true);
    final (region, error) = await locateRegion();
    if (!mounted) return;
    setState(() {
      _locating = false;
      if (region != null) _region = region;
    });
    if (error != null) {
      _say(switch (error) {
        LocateError.off => 'Location is turned off. Choose your region from the list.',
        LocateError.denied => 'Location permission was not given. Choose your region from the list.',
        LocateError.outside => 'You seem to be outside Korea. Choose a region from the list.',
        LocateError.failed => "Couldn't find your location. Choose your region from the list.",
      });
    }
  }

  Future<void> _upload() async {
    final api = ref.read(communityApiProvider);
    final photo = _clean;
    if (api == null || photo == null) return;
    if (_text.text.trim().isEmpty) {
      _say('Enter the text on the sign (up to 60 characters).');
      return;
    }
    setState(() => _uploading = true);
    try {
      await api.createPost(jpeg: photo, text: _text.text.trim(), meaning: _meaning.text.trim(), region: _region);
      if (!mounted) return;
      _say('Shared with the community');
      Navigator.of(context).pop(true);
    } on CommunityError catch (e) {
      if (mounted) _say(e.message);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final photo = _clean;
    final canUpload = photo != null && _checked && !_uploading && _text.text.trim().isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: Text(context.t('Share a sign'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
            // 1. Photo and preview
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: AspectRatio(
                aspectRatio: 4 / 3,
                child: ColoredBox(
                  color: theme.colorScheme.surfaceContainerHigh,
                  child: _preparing
                      ? Center(
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            const CircularProgressIndicator(),
                            const SizedBox(height: 8),
                            Text(context.t('Checking the photo and removing location data…')),
                          ]),
                        )
                      : photo == null
                          ? Center(
                              child: Text(context.t('Choose a sign photo to share.'), style: theme.textTheme.bodyLarge),
                            )
                          : Image.memory(photo, fit: BoxFit.contain),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _preparing || _uploading ? null : () => _pick(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: Text(context.t(photo == null ? 'Choose a photo' : 'Another photo')),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _preparing || _uploading ? null : () => _pick(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: Text(context.t('Take a photo')),
                ),
              ),
            ]),
            if (photo != null) ...[
              const SizedBox(height: 4),
              Row(children: [
                Icon(Icons.verified_user_outlined, size: 16, color: theme.colorScheme.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    context.t(_hadLocation
                        ? 'Location data (GPS) was found and removed from this photo.'
                        : 'Location and other hidden data are removed before upload.'),
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ]),
            ],
            const SizedBox(height: 16),
            // 2. Privacy
            Card(
              color: theme.colorScheme.tertiaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(Icons.privacy_tip_outlined, color: theme.colorScheme.onTertiaryContainer),
                    const SizedBox(width: 8),
                    Text(context.t('Before you share'), style: theme.textTheme.titleMedium?.copyWith(color: theme.colorScheme.onTertiaryContainer)),
                  ]),
                  const SizedBox(height: 6),
                  Text(
                    context.t('Everyone can see shared photos. Make sure no faces, car number plates, phone numbers or home addresses are visible. If they are, choose another photo.'),
                    style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onTertiaryContainer),
                  ),
                  CheckboxListTile(
                    key: const ValueKey('privacy-check'),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _checked,
                    onChanged: photo == null ? null : (v) => setState(() => _checked = v ?? false),
                    title: Text(context.t('I checked: nothing personal is visible')),
                  ),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            // 3. Text, meaning, region
            TextField(
              key: const ValueKey('post-text'),
              controller: _text,
              maxLength: 60,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: context.t('Text on the sign'), hintText: '품절'),
            ),
            TextField(
              key: const ValueKey('post-meaning'),
              controller: _meaning,
              maxLength: 200,
              decoration: InputDecoration(labelText: context.t('Meaning'), hintText: context.t('Sold out')),
            ),
            const SizedBox(height: 4),
            Row(children: [
              Expanded(
                child: DropdownButtonFormField<String?>(
                  initialValue: _region,
                  key: ValueKey(_region),
                  decoration: InputDecoration(labelText: context.t('Region (optional)')),
                  items: [
                    DropdownMenuItem(value: null, child: Text(context.t('Not set'))),
                    for (final r in regions) DropdownMenuItem(value: r, child: Text(r)),
                  ],
                  onChanged: (r) => setState(() => _region = r),
                ),
              ),
              const SizedBox(width: 8),
              _locating
                  ? const Padding(padding: EdgeInsets.all(12), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
                  : IconButton.outlined(
                      tooltip: context.t('Find my region'),
                      onPressed: _locate,
                      icon: const Icon(Icons.my_location),
                    ),
            ]),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: canUpload ? _upload : null,
              icon: _uploading
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.cloud_upload_outlined),
              label: Text(context.t('Share')),
            ),
            const SizedBox(height: 6),
            if (photo != null && !_checked)
              Text(context.t('Check the privacy box to share.'), textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
            TextButton(
              onPressed: _uploading ? null : () => Navigator.of(context).pop(false),
              child: Text(context.t('Cancel')),
            ),
          ]),
        ),
      ),
    );
  }
}
