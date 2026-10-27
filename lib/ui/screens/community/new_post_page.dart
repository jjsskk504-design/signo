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
import '../../theme.dart';
import '../../widgets/photo_quality_sheet.dart';
import 'community_widgets.dart';

/// Writes a post: what kind it is (question, call for help, information,
/// chat), the poster's words, the sign photo (picked or taken, checked),
/// the privacy notes, optionally the text on the sign, its meaning and a
/// region, then uploads. Either the words or the sign's text is enough. The
/// photo is re-encoded on the phone so it carries no location or other
/// metadata, and the server strips it again.
class NewPostPage extends ConsumerStatefulWidget {
  const NewPostPage({super.key, this.photo, this.text, this.meaning, this.category});

  /// A photo to start with (from the camera result page).
  final Uint8List? photo;
  final String? text;
  final String? meaning;

  /// The kind of post to start with (the feed's open category).
  final PostCategory? category;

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

  /// The 시·도 and 시·군·구 found at the position, shown under the region.
  String? _place;
  // A sign read in the camera is shared as information; otherwise a question.
  late PostCategory _category = widget.category ?? ((widget.text ?? '').isNotEmpty ? PostCategory.info : PostCategory.question);
  final _body = TextEditingController();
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
    _body.dispose();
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
    // A server (not the artifact page) can name the district from the
    // position; then the person is told it goes there.
    final api = ref.read(communityApiProvider);
    final server = api != null && api.base.isNotEmpty;
    final agree = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.t('Use your location?')),
        content: Text(ctx.t(server
            ? 'Your location is used once, only to pick your region (such as 서울). To name your district, a rough position (about 100 m) is sent once through the app server to Kakao Maps. Only the region name is posted; your position is never saved.'
            : 'Your location is used once, on this phone, only to pick your region (such as 서울). Only the region name is posted; your exact position is never saved or sent.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.t('Choose myself'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.t('Find my region'))),
        ],
      ),
    );
    if (agree != true || !mounted) return;
    setState(() {
      _locating = true;
      _place = null;
    });
    final (found, error) = await locateRegion();
    var region = found?.region;
    String? place;
    // The district, where the server can name it; without it, the region
    // found on the phone stands.
    if (found != null && server) {
      try {
        final r = await api.regionAt(found.lat, found.lng);
        if (r.region != null) region = r.region;
        if (r.sido != null) place = [r.sido, r.district].whereType<String>().join(' ');
      } on CommunityError catch (e) {
        debugPrint('No district for the position: ${e.code}');
      }
    }
    if (!mounted) return;
    setState(() {
      _locating = false;
      if (region != null) _region = region;
      _place = place;
    });
    if (error != null) {
      _say(switch (error) {
        LocateError.off => 'Location is turned off. Choose your region from the list.',
        LocateError.denied => 'Location permission was not given. Choose your region from the list.',
        LocateError.blocked =>
          "Location can't be used inside the Claude artifact view: it gives the page no location access. Choose your region from the list.",
        LocateError.unsupported => "This browser can't share your location. Choose your region from the list.",
        LocateError.insecure => 'Location works only on a secure (https) page. Choose your region from the list.',
        LocateError.timeout => 'Finding your location took too long. Try again outdoors, or choose your region from the list.',
        LocateError.outside => 'You seem to be outside Korea. Choose a region from the list.',
        LocateError.failed => "Couldn't find your location. Choose your region from the list.",
      });
    }
  }

  Future<void> _upload() async {
    final api = ref.read(communityApiProvider);
    final photo = _clean;
    if (api == null || photo == null) return;
    if (!_hasContent) {
      _say('Write what the post is about.');
      return;
    }
    setState(() => _uploading = true);
    try {
      await api.createPost(
        jpeg: photo,
        category: _category,
        body: _body.text.trim(),
        text: _text.text.trim(),
        meaning: _meaning.text.trim(),
        region: _region,
      );
      if (!mounted) return;
      _say('Shared with the community');
      Navigator.of(context).pop(true);
    } on CommunityError catch (e) {
      if (mounted) _say(e.message);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  bool get _hasContent => _body.text.trim().isNotEmpty || _text.text.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final photo = _clean;
    final canUpload = photo != null && _checked && !_uploading && _hasContent;
    return Scaffold(
      appBar: AppBar(title: Text(context.t('New post'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
            // 0. What kind of post, and its words
            Text(context.t('Category'), style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final c in PostCategory.values)
                ChoiceChip(
                  key: ValueKey('new-post-category-${c.name}'),
                  label: Text(context.t(c.label)),
                  selected: _category == c,
                  showCheckmark: false,
                  selectedColor: categoryColor(c),
                  labelStyle: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: _category == c ? const Color(0xFF14180F) : theme.colorScheme.onSurface,
                  ),
                  side: BorderSide(color: categoryColor(c).withValues(alpha: .6)),
                  onSelected: (_) => setState(() => _category = c),
                ),
            ]),
            const SizedBox(height: 14),
            TextField(
              key: const ValueKey('new-post-words'),
              controller: _body,
              maxLength: 500,
              minLines: 3,
              maxLines: 6,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: context.t('Your post'),
                hintText: context.t('What is this sign? What does it mean?'),
                alignLabelWithHint: true,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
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
              decoration: InputDecoration(labelText: context.t('Text on the sign (optional)'), hintText: '품절'),
            ),
            TextField(
              key: const ValueKey('post-meaning'),
              controller: _meaning,
              maxLength: 200,
              decoration: InputDecoration(labelText: context.t('Meaning (optional)'), hintText: context.t('Sold out')),
            ),
            const SizedBox(height: 4),
            Row(children: [
              Expanded(
                child: DropdownButtonFormField<String?>(
                  initialValue: _region,
                  key: ValueKey(_region),
                  decoration: InputDecoration(
                    labelText: context.t('Region (optional)'),
                    // Where the position was found (not posted).
                    helperText: _place == null ? null : context.t('Your location: {place}', {'place': _place}),
                  ),
                  items: [
                    DropdownMenuItem(value: null, child: Text(context.t('Not set'))),
                    for (final r in regions) DropdownMenuItem(value: r, child: Text(r)),
                  ],
                  onChanged: (r) => setState(() {
                    _region = r;
                    _place = null;
                  }),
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
              key: const ValueKey('post-share'),
              style: FilledButton.styleFrom(backgroundColor: AppTheme.lime, foregroundColor: AppTheme.onLime, minimumSize: const Size.fromHeight(52)),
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
