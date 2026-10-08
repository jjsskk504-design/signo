import 'package:flutter/material.dart';

/// Web builds can't take photos, so there are no device photos to show.
Widget localFileImage(String path, {BoxFit fit = BoxFit.contain, int? cacheWidth, String? semanticLabel}) =>
    const SizedBox.shrink();

Future<void> deleteLocalFile(String path) async {}

Future<void> initLocalFiles() async {}

String resolveLocalFile(String path) => path;

Future<String> keepLocalFile(String source, String name) => throw UnsupportedError('No device files on the web');
