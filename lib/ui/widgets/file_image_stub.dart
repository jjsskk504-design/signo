import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

/// The web build has no device files: the photos it keeps (the photo a word
/// in the word book was read from) go into the browser's IndexedDB, under
/// paths `idb:name`.
const _idb = 'idb:';
const _dbName = 'signo-photos', _storeName = 'photos';

Future<web.IDBDatabase?>? _opening;

/// Photos read once, so lists don't read them again on every build.
final _read = <String, Uint8List?>{};

/// Completes with what [request] gives back.
Future<JSAny?> _done(web.IDBRequest request) {
  final done = Completer<JSAny?>();
  request.onsuccess = ((web.Event _) => done.complete(request.result)).toJS;
  request.onerror = ((web.Event _) => done.completeError(StateError('IndexedDB: ${request.error?.message}'))).toJS;
  return done.future;
}

/// The photo database, or null where the browser has none (some private
/// windows): photos are then not kept, as before.
Future<web.IDBDatabase?> _db() => _opening ??= () async {
      try {
        final open = web.window.indexedDB.open(_dbName, 1);
        open.onupgradeneeded = ((web.Event _) {
          final db = open.result! as web.IDBDatabase;
          if (!db.objectStoreNames.contains(_storeName)) db.createObjectStore(_storeName);
        }).toJS;
        return await _done(open) as web.IDBDatabase;
      } catch (e) {
        debugPrint('No photo storage in this browser: $e');
        return null;
      }
    }();

web.IDBObjectStore _store(web.IDBDatabase db, String mode) => db.transaction(_storeName.toJS, mode).objectStore(_storeName);

Future<void> initLocalFiles() async => _db();

String resolveLocalFile(String path) => path;

/// The device photos of the phone apps cannot be copied in a browser.
Future<String> keepLocalFile(String source, String name) => throw UnsupportedError('No device files on the web');

/// Keeps [jpeg] as [name], 1280 pixels on its long side at most (it is
/// shown, not read again), and returns the path to store.
Future<String> keepPhotoBytes(Uint8List jpeg, String name) async {
  final db = await _db();
  if (db == null) throw UnsupportedError('No photo storage in this browser');
  final bytes = await _smaller(jpeg, 1280);
  await _done(_store(db, 'readwrite').put(bytes.toJS, name.toJS));
  _read[name] = bytes;
  return '$_idb$name';
}

/// [jpeg] redrawn at [maxSide] on its long side when it is larger.
Future<Uint8List> _smaller(Uint8List jpeg, int maxSide) async {
  final bitmap = await web.window.createImageBitmap(web.Blob([jpeg.toJS].toJS)).toDart;
  final longest = bitmap.width > bitmap.height ? bitmap.width : bitmap.height;
  if (longest <= maxSide) {
    bitmap.close();
    return jpeg;
  }
  final w = (bitmap.width * maxSide / longest).round(), h = (bitmap.height * maxSide / longest).round();
  final canvas = web.HTMLCanvasElement()
    ..width = w
    ..height = h;
  (canvas.getContext('2d')! as web.CanvasRenderingContext2D).drawImage(bitmap, 0, 0, w, h);
  bitmap.close();
  final done = Completer<web.Blob>();
  canvas.toBlob(
    ((web.Blob? b) => b == null ? done.completeError(StateError('Could not encode the photo')) : done.complete(b)).toJS,
    'image/jpeg',
    0.85.toJS,
  );
  final buffer = await (await done.future).arrayBuffer().toDart;
  return buffer.toDart.asUint8List();
}

Future<Uint8List?> _load(String name) async {
  if (_read.containsKey(name)) return _read[name];
  final db = await _db();
  final value = db == null ? null : await _done(_store(db, 'readonly').get(name.toJS));
  return _read[name] = value == null ? null : (value as JSUint8Array).toDart;
}

/// A photo kept in the browser; nothing for other paths.
Widget localFileImage(String path, {BoxFit fit = BoxFit.contain, int? cacheWidth, String? semanticLabel}) =>
    path.startsWith(_idb)
        ? _KeptPhoto(path.substring(_idb.length), fit: fit, cacheWidth: cacheWidth, semanticLabel: semanticLabel)
        : const SizedBox.shrink();

class _KeptPhoto extends StatefulWidget {
  const _KeptPhoto(this.name, {required this.fit, this.cacheWidth, this.semanticLabel});

  final String name;
  final BoxFit fit;
  final int? cacheWidth;
  final String? semanticLabel;

  @override
  State<_KeptPhoto> createState() => _KeptPhotoState();
}

class _KeptPhotoState extends State<_KeptPhoto> {
  late Future<Uint8List?> _bytes = _load(widget.name);

  @override
  void didUpdateWidget(_KeptPhoto old) {
    super.didUpdateWidget(old);
    if (old.name != widget.name) _bytes = _load(widget.name);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
        future: _bytes,
        initialData: _read[widget.name],
        builder: (context, snap) {
          final bytes = snap.data;
          if (bytes != null) {
            return Image.memory(
              bytes,
              fit: widget.fit,
              cacheWidth: widget.cacheWidth,
              gaplessPlayback: true,
              semanticLabel: widget.semanticLabel,
              excludeFromSemantics: widget.semanticLabel == null,
            );
          }
          if (snap.connectionState != ConnectionState.done) return const SizedBox.shrink();
          return Center(child: Icon(Icons.broken_image_outlined, color: Theme.of(context).colorScheme.outline));
        },
      );
}

/// Removes a kept photo; missing ones are fine.
Future<void> deleteLocalFile(String path) async {
  if (!path.startsWith(_idb)) return;
  final name = path.substring(_idb.length);
  _read.remove(name);
  try {
    final db = await _db();
    if (db != null) await _done(_store(db, 'readwrite').delete(name.toJS));
  } catch (_) {}
}

/// The bytes of a photo kept in the browser.
Future<Uint8List> readLocalFile(String path) async {
  final bytes = path.startsWith(_idb) ? await _load(path.substring(_idb.length)) : null;
  if (bytes == null) throw StateError('The photo is not kept in this browser');
  return bytes;
}
