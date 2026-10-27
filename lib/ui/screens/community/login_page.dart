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
  final _email = TextEditingController();
  bool _signUp = false;
  bool _busy = false;
  String? _error;

  /// Something to know, not something wrong (shown plainly, not in red).
  String? _notice;

  @override
  void dispose() {
    _name.dispose();
    _password.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final api = ref.read(communityApiProvider);
    if (api == null) return;
    // Say what is missing at once, before asking the server.
    final email = _email.text.trim();
    final missing = _name.text.trim().isEmpty || _password.text.isEmpty
        ? 'Enter your name and password.'
        : _signUp && _password.text.length < 6
            ? 'Use at least 6 characters for the password.'
            : _signUp && email.isNotEmpty && !looksLikeEmail(email)
                ? 'Enter a valid email address.'
                : null;
    if (missing != null) {
      setState(() => _error = context.t(missing));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      if (_signUp) {
        final password = _password.text;
        final r = await api.signUp(_name.text.trim(), password);
        ref.read(accountProvider.notifier).signedIn(r.member);
        if (!mounted) return;
        setState(() => _busy = false);
        await showRecoveryCode(context, r.recoveryCode);
        // The email for password resets, confirmed by a code sent to it.
        if (email.isNotEmpty && mounted) await addResetEmail(context, ref, email, password);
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
          _notice = context.t('This Claude account already has the community name {name}. Sign in with it, or reset the password with your recovery code.', {'name': existing});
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
                _notice = null;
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
            if (_signUp) ...[
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('login-email'),
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: InputDecoration(
                  labelText: context.t('Email (optional)'),
                  helperText: context.t('For a code to reset your password if you forget it.'),
                  helperMaxLines: 2,
                ),
              ),
            ],
            if (_notice != null) ...[
              const SizedBox(height: 12),
              InfoNote(_notice!, key: const ValueKey('login-notice')),
            ],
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
                        final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const ForgotPasswordPage()));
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

/// Whether [value] looks like an email address (the server checks again).
bool looksLikeEmail(String value) => RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value.trim());

/// Something to know, not something wrong: shown in the page's own quiet
/// colours with an info mark, never in the error red.
class InfoNote extends StatelessWidget {
  const InfoNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.only(top: 2, right: 8),
        child: Icon(Icons.info_outline_rounded, size: 18, color: theme.colorScheme.primary),
      ),
      Expanded(child: Text(text, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant))),
    ]);
  }
}

/// Forgot the password: a code to the account's verified email, then a new
/// password (typed twice). The server answers the same for any address, so
/// this page never says whether one has an account. Afterwards every
/// sign-in has ended: this device signs out and the member signs in again.
/// Without email on the server, the recovery code is the way. Pops with
/// true when signed in (by a recovery code).
class ForgotPasswordPage extends ConsumerStatefulWidget {
  const ForgotPasswordPage({super.key});

  @override
  ConsumerState<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

enum _ForgotStep { email, code, password }

class _ForgotPasswordPageState extends ConsumerState<ForgotPasswordPage> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  var _step = _ForgotStep.email;
  String? _resetToken;
  bool _busy = false;
  String? _error;
  String? _notice;

  /// This server can't send email: the recovery code is the way.
  bool _noEmail = false;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function(CommunityApi api) work) async {
    final api = ref.read(communityApiProvider);
    if (api == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work(api);
    } on CommunityError catch (e) {
      if (mounted) {
        setState(() {
          _error = context.t(e.message);
          _noEmail = e.code == 'email_not_configured';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendCode() async {
    final email = _email.text.trim();
    if (!looksLikeEmail(email)) {
      setState(() => _error = context.t('Enter a valid email address.'));
      return;
    }
    await _run((api) async {
      final minutes = await api.forgotPassword(email);
      if (!mounted) return;
      setState(() {
        _step = _ForgotStep.code;
        _code.clear();
        _notice = context.t('If this email is verified for an account, a reset code has been sent. Enter it within {minutes} minutes. Check your spam folder too.', {'minutes': '$minutes'});
      });
    });
  }

  Future<void> _checkCode() async {
    if (_code.text.trim().isEmpty) {
      setState(() => _error = context.t('Enter the code from the email.'));
      return;
    }
    await _run((api) async {
      final token = await api.checkResetCode(_email.text.trim(), _code.text);
      if (!mounted) return;
      setState(() {
        _resetToken = token;
        _step = _ForgotStep.password;
        _notice = null;
      });
    });
  }

  Future<void> _setPassword() async {
    final missing = _password.text.length < 6
        ? 'Use at least 6 characters for the password.'
        : _password.text != _confirm.text
            ? 'The passwords do not match.'
            : null;
    if (missing != null) {
      setState(() => _error = context.t(missing));
      return;
    }
    await _run((api) async {
      await api.setPasswordWith(_resetToken!, _password.text);
      // Every sign-in ended on the server, this device's too.
      if (ref.read(accountProvider) != null) await ref.read(accountProvider.notifier).signedOutHere();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(context.t('Your password was changed. Sign in with the new password.'))));
      Navigator.of(context).pop(false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget field(String key, TextEditingController c, String label,
            {bool secret = false, TextInputType? type, String? helper, VoidCallback? submit}) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(
            key: ValueKey(key),
            controller: c,
            obscureText: secret,
            keyboardType: type,
            textCapitalization: key == 'forgot-code' ? TextCapitalization.characters : TextCapitalization.none,
            autofillHints: secret ? const [AutofillHints.newPassword] : (type == TextInputType.emailAddress ? const [AutofillHints.email] : null),
            onSubmitted: submit == null ? null : (_) => submit(),
            decoration: InputDecoration(labelText: context.t(label), helperText: helper),
          ),
        );
    final (intro, action, onAction) = switch (_step) {
      _ForgotStep.email => (
          'Enter the email you added and verified for this account. We will send a code to reset your password.',
          'Send reset code',
          _sendCode,
        ),
      _ForgotStep.code => ('Enter the code from the email.', 'Verify code', _checkCode),
      _ForgotStep.password => ('Choose a new password.', 'Change password', _setPassword),
    };
    return Scaffold(
      appBar: AppBar(title: Text(context.t('Forgot password'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: ListView(padding: const EdgeInsets.all(20), children: [
            Text(context.t(intro), key: const ValueKey('forgot-intro'), style: theme.textTheme.bodyMedium),
            const SizedBox(height: 16),
            if (_step == _ForgotStep.email) field('forgot-email', _email, 'Email', type: TextInputType.emailAddress, submit: _sendCode),
            if (_step == _ForgotStep.code) field('forgot-code', _code, 'Code from the email', submit: _checkCode),
            if (_step == _ForgotStep.password) ...[
              field('forgot-password', _password, 'New password', secret: true, helper: context.t('At least 6 characters')),
              field('forgot-confirm', _confirm, 'Confirm new password', secret: true, submit: _setPassword),
            ],
            if (_notice != null) ...[InfoNote(_notice!, key: const ValueKey('forgot-notice')), const SizedBox(height: 12)],
            if (_error != null) ...[
              Text(_error!, key: const ValueKey('forgot-error'), style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error)),
              const SizedBox(height: 12),
            ],
            const SizedBox(height: 8),
            FilledButton(
              key: const ValueKey('forgot-action'),
              onPressed: _busy || _noEmail ? null : onAction,
              child: _busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(context.t(action)),
            ),
            if (_step == _ForgotStep.code)
              TextButton(
                key: const ValueKey('forgot-resend'),
                onPressed: _busy ? null : _sendCode,
                child: Text(context.t('Send the code again')),
              ),
            const SizedBox(height: 16),
            if (_step == _ForgotStep.email)
              TextButton(
                key: const ValueKey('forgot-recovery'),
                onPressed: _busy
                    ? null
                    : () async {
                        final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const ResetPasswordPage()));
                        if (ok == true && context.mounted) Navigator.of(context).pop(true);
                      },
                child: Text(context.t('Use a recovery code instead')),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Makes [email] the signed-in member's email for password resets: a code
/// is sent to it and typed in here. True when it was confirmed. Says so
/// plainly when this server can't send email.
Future<bool> addResetEmail(BuildContext context, WidgetRef ref, String email, String password) async {
  final api = ref.read(communityApiProvider);
  if (api == null) return false;
  void say(String key, [Map<String, String> args = const {}]) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(context.t(key, args))));
  }

  final int minutes;
  try {
    minutes = await api.addResetEmail(email, password);
  } on CommunityError catch (e) {
    say(e.code == 'email_not_configured' ? "Email can't be verified on this server yet. You can add it later from the account menu." : e.message);
    return false;
  }
  if (!context.mounted) return false;
  final verified = await showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _EmailCodeDialog(api: api, email: email, minutes: minutes),
  );
  if (verified == null) return false;
  say('Email verified: {email}', {'email': verified});
  return true;
}

/// Asks for the code sent to [email] and confirms it; pops with the email kept.
class _EmailCodeDialog extends StatefulWidget {
  const _EmailCodeDialog({required this.api, required this.email, required this.minutes});

  final CommunityApi api;
  final String email;
  final int minutes;

  @override
  State<_EmailCodeDialog> createState() => _EmailCodeDialogState();
}

class _EmailCodeDialogState extends State<_EmailCodeDialog> {
  final _code = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    setState(() => _busy = true);
    try {
      final kept = await widget.api.verifyResetEmail(_code.text);
      if (mounted) Navigator.pop(context, kept);
    } on CommunityError catch (e) {
      if (mounted) setState(() => _error = context.t(e.message));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(context.t('Verify your email')),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(context.t('Enter the code sent to {email}. It works for {minutes} minutes.', {'email': widget.email, 'minutes': '${widget.minutes}'})),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('verify-email-code'),
            controller: _code,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            onSubmitted: (_) => _verify(),
            decoration: InputDecoration(labelText: context.t('Code from the email'), errorText: _error, errorMaxLines: 3),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('Later'))),
          FilledButton(key: const ValueKey('verify-email-submit'), onPressed: _busy ? null : _verify, child: Text(context.t('Verify'))),
        ],
      );
}

/// The account menu's "Email for password reset": shows the verified email,
/// and adds or changes it (the password, then a code sent to it).
Future<void> manageResetEmail(BuildContext context, WidgetRef ref) async {
  final api = ref.read(communityApiProvider);
  if (api == null) return;
  void say(String key) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(context.t(key))));
  }

  ({String? email, bool available}) status;
  try {
    status = await api.resetEmail();
  } on CommunityError catch (e) {
    say(e.message);
    return;
  }
  if (!context.mounted) return;
  final entered = await showDialog<({String email, String password})>(
    context: context,
    builder: (_) => _ResetEmailDialog(current: status.email, available: status.available),
  );
  if (entered == null || !context.mounted) return;
  if (!looksLikeEmail(entered.email)) {
    say('Enter a valid email address.');
    return;
  }
  await addResetEmail(context, ref, entered.email, entered.password);
}

/// The email for password resets as it is, and fields to add or change it.
class _ResetEmailDialog extends StatefulWidget {
  const _ResetEmailDialog({required this.current, required this.available});

  final String? current;
  final bool available;

  @override
  State<_ResetEmailDialog> createState() => _ResetEmailDialogState();
}

class _ResetEmailDialogState extends State<_ResetEmailDialog> {
  late final _email = TextEditingController(text: widget.current ?? '');
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.current;
    return AlertDialog(
      title: Text(context.t('Email for password reset')),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(current == null ? context.t('No email added yet.') : context.t('Verified: {email}', {'email': current}),
            key: const ValueKey('reset-email-status')),
        const SizedBox(height: 12),
        if (!widget.available)
          InfoNote(context.t("Email can't be verified on this server yet. You can add it later from the account menu."))
        else ...[
          Text(context.t('Enter the email and your password. A code will be sent to the email.')),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('reset-email-address'),
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(labelText: context.t('Email')),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const ValueKey('reset-email-password'),
            controller: _password,
            obscureText: true,
            decoration: InputDecoration(labelText: context.t('Password')),
          ),
        ],
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('Cancel'))),
        if (widget.available)
          FilledButton(
            onPressed: () => Navigator.pop(context, (email: _email.text.trim(), password: _password.text)),
            child: Text(context.t('Send code')),
          ),
      ],
    );
  }
}
