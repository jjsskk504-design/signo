import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

String? _documents;

/// Finds the app's documents folder once at start-up. My Signs photos are
/// stored relative to it, because iOS moves the app's folder on updates.
Future<void> initLocalFiles() async {
  try {
    _documents = (await getApplicationDocumentsDirectory()).path;
  } catch (_) {
    _documents = null;
  }
}

/// Where My Signs photos are kept, relative to the documents folder.
const mySignsFolder = 'my_signs';

/// The absolute path of a stored photo path (relative paths are inside the
/// documents folder; absolute ones are used as they are).
String resolveLocalFile(String path) {
  final absolute = path.startsWith('/') || RegExp(r'^[A-Za-z]:[\\/]').hasMatch(path);
  return absolute || _documents == null ? path : '$_documents/$path';
}

/// Copies [source] into the My Signs folder as [name] and returns the path
/// to store (relative to the documents folder).
Future<String> keepLocalFile(String source, String name) async {
  final docs = _documents ?? (await getApplicationDocumentsDirectory()).path;
  _documents = docs;
  await Directory('$docs/$mySignsFolder').create(recursive: true);
  await File(source).copy('$docs/$mySignsFolder/$name');
  return '$mySignsFolder/$name';
}

/// Writes [jpeg] into the My Signs folder as [name] and returns the path to
/// store (relative to the documents folder).
Future<String> keepPhotoBytes(Uint8List jpeg, String name) async {
  final docs = _documents ?? (await getApplicationDocumentsDirectory()).path;
  _documents = docs;
  await Directory('$docs/$mySignsFolder').create(recursive: true);
  await File('$docs/$mySignsFolder/$name').writeAsBytes(jpeg);
  return '$mySignsFolder/$name';
}

/// A photo saved on the device (My Signs).
Widget localFileImage(String path, {BoxFit fit = BoxFit.contain, int? cacheWidth, String? semanticLabel}) => Image.file(
      File(resolveLocalFile(path)),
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
    await File(resolveLocalFile(path)).delete();
  } catch (_) {}
}

/// The bytes of a stored photo.
Future<Uint8List> readLocalFile(String path) => File(resolveLocalFile(path)).readAsBytes();
