import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/strings.dart';
import '../ui/theme.dart';

/// Web build: the camera scanner needs the phone app (ML Kit and device
/// sensors are not available in the browser build). The page keeps the
/// camera's dark look and says so.
class ScanPage extends StatelessWidget {
  const ScanPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
              child: Row(children: [
                IconButton(
                  tooltip: context.t('Close'),
                  style: IconButton.styleFrom(
                    backgroundColor: const Color(0xFF1A1E1B),
                    foregroundColor: Colors.white,
                    side: BorderSide(color: Colors.white.withValues(alpha: .12)),
                  ),
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ]),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xFF111412),
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(color: Colors.white.withValues(alpha: .08)),
                  ),
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.photo_camera_outlined, size: 56, color: AppTheme.lime),
                        const SizedBox(height: 14),
                        Text(context.t('Read a sign'),
                            style: theme.textTheme.titleLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 8),
                        Text(
                          context.t('Scanning signs with the camera works in the Android and iOS app.'),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white70),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
