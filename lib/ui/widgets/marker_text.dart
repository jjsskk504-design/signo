import 'package:flutter/material.dart';

import '../theme.dart';

/// Text run through with a highlighter: the app's mark for "this is the
/// text that matters" (the wordmark, chosen text on photos). Always ink on
/// yellow, so it reads the same in light and dark themes.
class MarkerText extends StatelessWidget {
  const MarkerText(this.text, {super.key, this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: [0, .18, .18, .9, .9],
          colors: [Colors.transparent, Colors.transparent, AppTheme.marker, AppTheme.marker, Colors.transparent],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Text(text, style: style?.copyWith(color: AppTheme.onMarker) ?? const TextStyle(color: AppTheme.onMarker)),
      ),
    );
  }
}
