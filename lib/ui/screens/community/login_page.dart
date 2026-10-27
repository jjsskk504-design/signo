import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
    // Say what is missing at once, before asking the server.
    final missing = _name.text.trim().isEmpty || _password.text.isEmpty
        ? 'Enter your name and password.'
        : _signUp && _password.text.length < 6
            ? 'Use at least 6 characters for the password.'
            : null;
    if (missing != null) {
      setState(() => _error = context.t(missing));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_signUp) {
        final r = await api.signUp(_name.text.trim(), _password.text);
        ref.read(accountProvider.notifier).signedIn(r.member);
        if (!mounted) return;
        setState(() => _busy = false);
        await showRecoveryCode(context, r.recoveryCode);
      } else {
        ref.read(accountProvider.notifier).signedIn(await api.logIn(_name.text.trim(), _password.text));
      }
      if (mounted) Navigator.of(context).pop(true);
    } on CommunityError catch (e) {
      if (!mounted) return;
      final existing = e.name;
      if (e.code == 'one_account' && existing != null) {
        // This Claude account has a name already: sign in with it instead,
        // the name filled in.
        setState(() {
          _signUp = false;
          _name.text = existing;
          _password.clear();
          _error = context.t('This Claude account already has the community name {name}. Sign in with it, or reset the password with your recovery code.', {'name': existing});
        });
      } else {
        setState(() => _error = context.t(e.message));
      }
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
            if (!_signUp)
              TextButton(
                key: const ValueKey('forgot-password'),
                onPressed: _busy
                    ? null
                    : () async {
                        final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const ResetPasswordPage()));
                        if (ok == true && context.mounted) Navigator.of(context).pop(true);
                      },
                child: Text(context.t('Forgot your password?')),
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

/// Shows a recovery code once, with a copy button, and asks the user to
/// confirm they kept it before closing.
Future<void> showRecoveryCode(BuildContext context, String code) {
  var kept = false;
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final theme = Theme.of(ctx);
        return AlertDialog(
          title: Text(ctx.t('Your recovery code')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(ctx.t('If you forget your password, this code lets you set a new one. Write it down or save it somewhere safe. It is shown only now.')),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
                decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(12)),
                child: SelectableText(
                  code,
                  key: const ValueKey('recovery-code'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(
                      letterSpacing: 1.5, fontWeight: FontWeight.w800, fontFeatures: const [FontFeature.tabularFigures()]),
                ),
              ),
              TextButton.icon(
                icon: const Icon(Icons.copy, size: 18),
                label: Text(ctx.t('Copy')),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: code));
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(SnackBar(content: Text(ctx.t('Copied'))));
                },
              ),
              CheckboxListTile(
                key: const ValueKey('recovery-kept'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: kept,
                onChanged: (v) => setState(() => kept = v ?? false),
                title: Text(ctx.t('I saved my recovery code')),
              ),
            ]),
          ),
          actions: [
            FilledButton(onPressed: kept ? () => Navigator.of(ctx).pop() : null, child: Text(ctx.t('Done'))),
          ],
        );
      },
    ),
  );
}

/// Forgot the password: the name and the recovery code set a new password.
/// Pops with true when signed in.
class ResetPasswordPage extends ConsumerStatefulWidget {
  const ResetPasswordPage({super.key});

  @override
  ConsumerState<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends ConsumerState<ResetPasswordPage> {
  final _name = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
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
      final r = await api.resetPassword(_name.text.trim(), _code.text, _password.text);
      ref.read(accountProvider.notifier).signedIn(r.member);
      if (!mounted) return;
      setState(() => _busy = false);
      // The used code is retired; the user needs the new one next time.
      await showRecoveryCode(context, r.recoveryCode);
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
      appBar: AppBar(title: Text(context.t('Reset password'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: ListView(padding: const EdgeInsets.all(20), children: [
            Text(context.t('Enter your name and the recovery code you got when you created the account, then choose a new password.'),
                style: theme.textTheme.bodyMedium),
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('reset-name'),
              controller: _name,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(labelText: context.t('Name')),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('reset-code'),
              controller: _code,
              textInputAction: TextInputAction.next,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(labelText: context.t('Recovery code'), hintText: 'K7QF-2M9X-HR4D-8WPA'),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('reset-password'),
              controller: _password,
              obscureText: true,
              autofillHints: const [AutofillHints.newPassword],
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(labelText: context.t('New password'), helperText: context.t('At least 6 characters')),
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
                  : Text(context.t('Set new password')),
            ),
            const SizedBox(height: 16),
            Text(
              context.t('No recovery code? Sign in on a device where you are still signed in and make a new one from the account menu, or create a new account.'),
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Makes a new recovery code for the signed-in member after asking for the
/// current password, then shows it.
Future<void> makeNewRecoveryCode(BuildContext context, WidgetRef ref) async {
  final api = ref.read(communityApiProvider);
  if (api == null) return;
  final c = TextEditingController();
  final password = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(ctx.t('New recovery code')),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(ctx.t('Your old recovery code will stop working. Enter your password to continue.')),
        const SizedBox(height: 12),
        TextField(
          controller: c,
          obscureText: true,
          autofocus: true,
          decoration: InputDecoration(labelText: ctx.t('Password')),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.t('Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(ctx.t('Continue'))),
      ],
    ),
  );
  c.dispose();
  if (password == null || !context.mounted) return;
  try {
    final code = await api.newRecoveryCode(password);
    if (context.mounted) await showRecoveryCode(context, code);
  } on CommunityError catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(context.t(e.message))));
    }
  }
}
