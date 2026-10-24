import 'package:flutter/material.dart';

import '../../domain/romanizer.dart';
import '../../l10n/strings.dart';

/// What the user confirmed in [showSignEditor].
class SignDraft {
  const SignDraft(this.korean, this.meaning);

  final String korean;
  final String meaning;
}

final _hangul = RegExp(r'[가-힣]');

/// Bottom sheet to save or edit a My Signs card: the Korean text (OCR can
/// misread, so it stays editable) with live romanization, and the meaning,
/// prefilled with the translation when there is one.
Future<SignDraft?> showSignEditor(
  BuildContext context, {
  required String korean,
  String meaning = '',
  String? title,
  String? action,
}) =>
    showModalBottomSheet<SignDraft>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => _SignEditor(
        korean: korean,
        meaning: meaning,
        title: title ?? ctx.t('Save to My Signs'),
        action: action ?? ctx.t('Save'),
      ),
    );

class _SignEditor extends StatefulWidget {
  const _SignEditor({required this.korean, required this.meaning, required this.title, required this.action});

  final String korean;
  final String meaning;
  final String title;
  final String action;

  @override
  State<_SignEditor> createState() => _SignEditorState();
}

class _SignEditorState extends State<_SignEditor> {
  late final _ko = TextEditingController(text: widget.korean);
  late final _meaning = TextEditingController(text: widget.meaning);

  @override
  void dispose() {
    _ko.dispose();
    _meaning.dispose();
    super.dispose();
  }

  bool get _valid => _hangul.hasMatch(_ko.text);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Above the keyboard when it is up, and above the system navigation bar
    // (the gesture handle) when it is not.
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom + MediaQuery.paddingOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(widget.title, style: theme.textTheme.titleLarge),
        const SizedBox(height: 16),
        TextField(
          key: const ValueKey('sign-korean'),
          controller: _ko,
          onChanged: (_) => setState(() {}),
          style: theme.textTheme.titleLarge,
          decoration: InputDecoration(
            labelText: context.t('Korean text'),
            border: const OutlineInputBorder(),
            errorText: _ko.text.isNotEmpty && !_valid ? context.t('Enter Korean text') : null,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _valid ? const Romanizer().romanize(_ko.text.trim()) : '—',
          style: theme.textTheme.titleMedium?.copyWith(color: theme.colorScheme.primary),
        ),
        const SizedBox(height: 14),
        TextField(
          key: const ValueKey('sign-meaning'),
          controller: _meaning,
          minLines: 1,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: context.t('Meaning'),
            hintText: context.t('What does it mean?'),
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: _valid ? () => Navigator.pop(context, SignDraft(_ko.text.trim(), _meaning.text.trim())) : null,
          child: Text(widget.action),
        ),
      ]),
    );
  }
}
