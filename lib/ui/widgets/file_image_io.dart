import 'dart:io';

import 'package:flutter/material.dart';

/// A photo saved on the device (My Signs).
Widget localFileImage(String path, {BoxFit fit = BoxFit.contain, int? cacheWidth, String? semanticLabel}) => Image.file(
      File(path),
      fit: fit,
      cacheWidth: cacheWidth,
      semanticLabel: semanticLabel,
      excludeFromSemantics: semanticLabel == null,
      errorBuilder: (context, error, stack) => const _MissingPhoto(),
    );

class _MissingPhoto extends StatelessWidget {
  const _MissingPhoto();

  @override
  Widget build(BuildContext context) =>
      Center(child: Icon(Icons.broken_image_outlined, color: Theme.of(context).colorScheme.outline));
}

/// Removes a My Signs photo from the device; missing files are fine.
Future<void> deleteLocalFile(String path) async {
  try {
    await File(path).delete();
  } catch (_) {}
}
