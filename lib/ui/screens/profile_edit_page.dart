import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../community/community_api.dart';
import '../../community/community_state.dart';
import '../../community/profile.dart';
import '../../l10n/strings.dart';
import '../widgets/profile_avatar.dart';
import 'community/login_page.dart';

/// Opens the profile editor for the signed-in member; when no one is signed
/// in, the sign-in page first, then the editor (what the learner meant to do).
Future<void> openProfileEditor(BuildContext context, WidgetRef ref) async {
  if (!await ensureSignedIn(context, ref) || !context.mounted) return;
  final Profile? profile;
  try {
    profile = await ref.read(myProfileProvider.future);
  } on CommunityError catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(context.t(e.message))));
    }
    return;
  }
  if (profile == null || !context.mounted) return;
  final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => ProfileEditPage(profile: profile!)));
  if (saved == true && context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(context.t('Your profile was saved.'))));
  }
}

/// Edits the signed-in member's photo, nickname and bio, with a preview.
/// Nothing changes until Save; Cancel leaves everything as it was. The
/// account name (which signs in) is shown but never changed here. Pops with
/// true when saved; a failed save says so and stays.
class ProfileEditPage extends ConsumerStatefulWidget {
  const ProfileEditPage({super.key, required this.profile});

  final Profile profile;

  @override
  ConsumerState<ProfileEditPage> createState() => _ProfileEditPageState();
}

class _ProfileEditPageState extends ConsumerState<ProfileEditPage> {
  late final _nickname = TextEditingController(text: widget.profile.nickname ?? '');
  late final _bio = TextEditingController(text: widget.profile.bio);

  /// The profile as saved so far (a photo may be saved before a failure).
  late Profile _current = widget.profile;

  /// A photo chosen and made ready, not saved yet.
  Uint8List? _newPhoto;

  /// Back to the default picture on save.
  bool _removePhoto = false;
  bool _busy = false;
  String? _error;
  String? _photoError;

  @override
  void initState() {
    super.initState();
    _nickname.addListener(_changed);
    _bio.addListener(_changed);
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    _nickname.dispose();
    _bio.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    setState(() => _photoError = null);
    final Uint8List? picked;
    try {
      picked = await ref.read(profilePhotoPickerProvider)(source);
    } catch (_) {
      if (mounted) {
        setState(() => _photoError = context.t(source == ImageSource.camera ? "The camera couldn't be opened here. Choose from the gallery instead." : "The photo couldn't be opened."));
      }
      return;
    }
    if (picked == null || !mounted) return;
    try {
      final ready = prepareAvatar(picked);
      setState(() {
        _newPhoto = ready;
        _removePhoto = false;
      });
    } on AvatarError catch (e) {
      setState(() => _photoError = context.t(e.message));
    }
  }

  void _useDefault() => setState(() {
        _newPhoto = null;
        _removePhoto = true;
        _photoError = null;
      });

  /// What the nickname field says is wrong, or null.
  String? _nicknameProblem() {
    final raw = _nickname.text;
    if (raw.isNotEmpty && raw.trim().isEmpty) return 'A nickname cannot be only spaces.';
    final n = raw.trim();
    if (n.isNotEmpty && n.characters.length < 2) return 'Use 2–20 letters, numbers, spaces or _ . - for the nickname.';
    return null;
  }

  Future<void> _save() async {
    final problem = _nicknameProblem();
    if (problem != null) {
      setState(() => _error = context.t(problem));
      return;
    }
    final api = ref.read(communityApiProvider);
    if (api == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final photo = _newPhoto;
      if (photo != null) {
        _current = await api.setAvatar(photo);
        _newPhoto = null;
      } else if (_removePhoto && _current.avatarUrl != null) {
        _current = await api.removeAvatar();
      }
      _removePhoto = false;
      _current = await api.updateProfile(nickname: _nickname.text.trim(), bio: _bio.text.trim());
      ref.read(myProfileProvider.notifier).saved(_current);
      if (mounted) Navigator.of(context).pop(true);
    } on CommunityError catch (e) {
      // What did save (a photo, say) shows; the rest is said to have failed.
      ref.read(myProfileProvider.notifier).saved(_current);
      if (mounted) setState(() => _error = context.t(e.message));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final p = widget.profile;
    final photoUrl = _removePhoto ? null : _current.avatarUrl;
    final hasPhoto = _newPhoto != null || photoUrl != null;
    final shownName = _nickname.text.trim().isEmpty ? p.name : _nickname.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    final muted = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final card = BoxDecoration(color: scheme.onSurface.withValues(alpha: .05), borderRadius: BorderRadius.circular(18));
    return Scaffold(
      appBar: AppBar(title: Text(context.t('Edit profile'))),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 28), children: [
              Center(child: ProfileAvatar(bytes: _newPhoto, url: photoUrl, size: 112)),
              const SizedBox(height: 12),
              Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
                OutlinedButton.icon(
                  key: const ValueKey('profile-photo-gallery'),
                  onPressed: _busy ? null : () => _pick(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined, size: 18),
                  label: Text(context.t('Gallery')),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('profile-photo-camera'),
                  onPressed: _busy ? null : () => _pick(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_outlined, size: 18),
                  label: Text(context.t('Camera')),
                ),
                TextButton.icon(
                  key: const ValueKey('profile-photo-default'),
                  onPressed: _busy || !hasPhoto ? null : _useDefault,
                  icon: const Icon(Icons.restart_alt_rounded, size: 18),
                  label: Text(context.t('Default picture')),
                ),
              ]),
              if (_photoError != null) ...[
                const SizedBox(height: 8),
                Text(_photoError!, key: const ValueKey('profile-photo-error'), textAlign: TextAlign.center, style: theme.textTheme.bodySmall?.copyWith(color: scheme.error)),
              ],
              const SizedBox(height: 20),
              // The account name signs in; it isn't changed here.
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: card,
                child: Row(children: [
                  Icon(Icons.lock_outline_rounded, size: 18, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(context.t('Account name (for signing in)'), style: muted),
                      Text('@${p.name}', key: const ValueKey('profile-account-name'), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 16),
              TextField(
                key: const ValueKey('profile-nickname'),
                controller: _nickname,
                enabled: !_busy,
                maxLength: 20,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: context.t('Nickname'),
                  helperText: context.t('Shown instead of your account name. Leave it empty to show @{name}.', {'name': p.name}),
                  helperMaxLines: 2,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const ValueKey('profile-bio'),
                controller: _bio,
                enabled: !_busy,
                maxLength: 150,
                minLines: 3,
                maxLines: 5,
                decoration: InputDecoration(labelText: context.t('About me'), alignLabelWithHint: true),
              ),
              const SizedBox(height: 12),
              Text(context.t('Preview'), style: theme.textTheme.titleSmall?.copyWith(color: scheme.primary)),
              const SizedBox(height: 8),
              Container(
                key: const ValueKey('profile-preview'),
                padding: const EdgeInsets.all(14),
                decoration: card,
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  ProfileAvatar(bytes: _newPhoto, url: photoUrl, size: 48, glow: false),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(shownName, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                      Text('@${p.name}', style: muted),
                      const SizedBox(height: 6),
                      Text(_bio.text.trim().isEmpty ? context.t('No bio yet.') : _bio.text.trim(),
                          style: theme.textTheme.bodyMedium?.copyWith(color: _bio.text.trim().isEmpty ? scheme.onSurfaceVariant : null)),
                    ]),
                  ),
                ]),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, key: const ValueKey('profile-error'), style: theme.textTheme.bodyMedium?.copyWith(color: scheme.error)),
              ],
              const SizedBox(height: 20),
              Row(children: [
                Expanded(
                  child: OutlinedButton(
                    key: const ValueKey('profile-cancel'),
                    onPressed: _busy ? null : () => Navigator.of(context).pop(false),
                    child: Text(context.t('Cancel')),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    key: const ValueKey('profile-save'),
                    onPressed: _busy ? null : _save,
                    child: _busy
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(context.t('Save')),
                  ),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}
