import 'package:flutter/material.dart';

import '../../l10n/strings.dart';
import '../../scan/quality/photo_quality.dart';

/// Explains what is wrong with a photo and how to take a better one. Never
/// blocks: the user can retake, or go on with this photo anyway. Returns
/// true to go on, false (or null when dismissed) to retake.
Future<bool> showPhotoQualitySheet(
  BuildContext context,
  List<PhotoIssue> issues, {
  String retakeLabel = 'Retake',
  String continueLabel = 'Read it anyway',
}) async {
  final go = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) {
      final theme = Theme.of(ctx);
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(ctx.t('Check your photo'), style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(ctx.t('Text may not be read correctly from this photo.'),
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            const SizedBox(height: 12),
            for (final i in issues)
              Padding(
                key: ValueKey('issue-${i.name}'),
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(_icon(i), color: theme.colorScheme.error),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(ctx.t(i.message), style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(ctx.t(i.tip), style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                    ]),
                  ),
                ]),
              ),
            const SizedBox(height: 4),
            FilledButton.icon(
              icon: const Icon(Icons.replay),
              onPressed: () => Navigator.pop(ctx, false),
              label: Text(ctx.t(retakeLabel)),
            ),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.t(continueLabel))),
          ]),
        ),
      );
    },
  );
  return go ?? false;
}

IconData _icon(PhotoIssue i) => switch (i) {
      PhotoIssue.blurry => Icons.blur_on,
      PhotoIssue.dark => Icons.brightness_low,
      PhotoIssue.smallText => Icons.zoom_in,
      PhotoIssue.unreadable => Icons.text_fields,
    };
