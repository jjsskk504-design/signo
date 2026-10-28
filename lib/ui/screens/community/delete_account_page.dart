import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../community/community_api.dart';
import '../../../community/community_state.dart';
import '../../../community/page_community_stub.dart' if (dart.library.js_interop) '../../../community/page_community_web.dart';
import '../../../l10n/strings.dart';
import 'login_page.dart';

/// Leaving the community. Nothing is deleted until the last step: this page
/// says what happens to each kind of data, asks the learner to confirm they
/// understand and to type their password, then asks once more. On success
/// the account and this device's learning data for it are gone and the
/// sign-in page opens; on failure it says so and nothing is shown as done.
class DeleteAccountPage extends ConsumerStatefulWidget {
  const DeleteAccountPage({super.key});

  @override
  ConsumerState<DeleteAccountPage> createState() => _DeleteAccountPageState();
}

class _DeleteAccountPageState extends ConsumerState<DeleteAccountPage> {
  final _password = TextEditingController();
  bool _understood = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _password.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    final api = ref.read(communityApiProvider);
    final member = ref.read(accountProvider);
    if (api == null || member == null) return;
    // The last step: once more, before anything is deleted.
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        return AlertDialog(
          title: Text(ctx.t('Delete your account?')),
          content: Text(ctx.t('This is the last step. Your account and the data above will be deleted and cannot be restored.')),
          actions: [
            TextButton(key: const ValueKey('delete-cancel'), onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.t('Cancel'))),
            FilledButton(
              key: const ValueKey('delete-confirm'),
              style: FilledButton.styleFrom(backgroundColor: theme.colorScheme.error, foregroundColor: theme.colorScheme.onError),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(ctx.t('Delete')),
            ),
          ],
        );
      },
    );
    if (sure != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await api.deleteAccount(_password.text);
      await ref.read(accountProvider.notifier).deletedHere(member.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(r.photosLeft > 0
              ? context.t('Your account was deleted. {count} photo(s) could not be removed from this copy of the app.', {'count': '${r.photosLeft}'})
              : context.t('Your account was deleted.')),
        ));
      await Navigator.of(context).pushReplacement(MaterialPageRoute<bool>(builder: (_) => const LoginPage()));
    } on CommunityError catch (e) {
      if (mounted) setState(() => _error = context.t(e.message));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final warn = theme.colorScheme.error;
    // The Artifact copy keeps photos in a store only its owner may clear.
    final onPage = kIsWeb && pageCommunityClient() != null;
    Widget point(IconData icon, String key) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.only(top: 2, right: 10), child: Icon(icon, size: 18, color: theme.colorScheme.onSurfaceVariant)),
            Expanded(child: Text(context.t(key), style: theme.textTheme.bodyMedium?.copyWith(height: 1.4))),
          ]),
        );
    return Scaffold(
      appBar: AppBar(title: Text(context.t('Delete account'))),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(padding: const EdgeInsets.all(20), children: [
              Row(children: [
                Icon(Icons.warning_amber_rounded, color: warn),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(context.t('Leaving deletes your community account. This cannot be undone.'),
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                ),
              ]),
              const SizedBox(height: 16),
              Text(context.t('What happens to your data'), style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary)),
              const SizedBox(height: 10),
              point(Icons.badge_outlined, 'Your name, password, recovery code, email for password reset and every sign-in are deleted.'),
              point(Icons.chat_bubble_outline, 'Your comments, likes and saves are deleted.'),
              point(Icons.photo_outlined,
                  'Your posts are deleted with their photos. Posts that others commented on, liked or saved stay so their comments are kept, but your name is removed and "Deleted account" is shown instead.'),
              point(Icons.menu_book_outlined,
                  "This account's word book, learning progress and badges are deleted from this device. Copies on other devices stay until you delete them there."),
              point(Icons.person_outline, 'Your name can be taken by someone else afterwards.'),
              if (onPage) ...[
                const SizedBox(height: 4),
                InfoNote(context.t("In this copy of the app, photos can only be deleted by the artifact's owner, so some of your photos may stay in its storage."),
                    key: const ValueKey('delete-page-note')),
              ],
              const SizedBox(height: 12),
              CheckboxListTile(
                key: const ValueKey('delete-understood'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _understood,
                onChanged: _busy ? null : (v) => setState(() => _understood = v ?? false),
                title: Text(context.t('I understand that this cannot be undone.')),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const ValueKey('delete-password'),
                controller: _password,
                obscureText: true,
                enabled: !_busy,
                autofillHints: const [AutofillHints.password],
                decoration: InputDecoration(labelText: context.t('Current password')),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, key: const ValueKey('delete-error'), style: theme.textTheme.bodyMedium?.copyWith(color: warn)),
              ],
              const SizedBox(height: 20),
              FilledButton(
                key: const ValueKey('delete-account'),
                style: FilledButton.styleFrom(backgroundColor: warn, foregroundColor: theme.colorScheme.onError),
                onPressed: _busy || !_understood || _password.text.isEmpty ? null : _delete,
                child: _busy
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(context.t('Delete account')),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                key: const ValueKey('delete-keep'),
                onPressed: _busy ? null : () => Navigator.of(context).pop(),
                child: Text(context.t('Keep my account')),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
