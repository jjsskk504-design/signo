import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../community/community_api.dart';
import '../../../community/community_state.dart';
import '../../../l10n/strings.dart';

/// Makes sure a member is signed in, opening the sign-in page when not.
/// True when signed in afterwards.
Future<bool> ensureSignedIn(BuildContext context, WidgetRef ref) async {
  if (ref.read(accountProvider) != null) return true;
  final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const LoginPage()));
  return ok == true && ref.read(accountProvider) != null;
}

/// Sign in or create a community account (a name and a password).
class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _name = TextEditingController();
  final _password = TextEditingController();
  bool _signUp = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final api = ref.read(communityApiProvider);
    if (api == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final m = _signUp ? await api.signUp(_name.text.trim(), _password.text) : await api.logIn(_name.text.trim(), _password.text);
      ref.read(accountProvider.notifier).signedIn(m);
      if (mounted) Navigator.of(context).pop(true);
    } on CommunityError catch (e) {
      if (mounted) setState(() => _error = context.t(e.message));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(context.t(_signUp ? 'Create an account' : 'Sign in'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: ListView(padding: const EdgeInsets.all(20), children: [
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: false, label: Text(context.t('Sign in'))),
                ButtonSegment(value: true, label: Text(context.t('Create an account'))),
              ],
              selected: {_signUp},
              onSelectionChanged: (s) => setState(() {
                _signUp = s.first;
                _error = null;
              }),
            ),
            const SizedBox(height: 20),
            TextField(
              key: const ValueKey('login-name'),
              controller: _name,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.username],
              decoration: InputDecoration(labelText: context.t('Name'), helperText: _signUp ? context.t('2–20 letters, numbers or _') : null),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('login-password'),
              controller: _password,
              obscureText: true,
              autofillHints: [_signUp ? AutofillHints.newPassword : AutofillHints.password],
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(labelText: context.t('Password'), helperText: _signUp ? context.t('At least 6 characters') : null),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(context.t(_signUp ? 'Create an account' : 'Sign in')),
            ),
            const SizedBox(height: 20),
            Text(
              context.t('Your word book, mission record and badges are kept separately for each account on this device.'),
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ]),
        ),
      ),
    );
  }
}
