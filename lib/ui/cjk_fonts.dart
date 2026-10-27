import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'cjk_fonts.g.dart';

/// The bundled Japanese and Chinese font pieces (tool/cjk_font_pieces.mjs),
/// for the web build only. On the web the engine can't use the phone's own
/// fonts and otherwise fetches Noto pieces from fonts.gstatic.com, which the
/// Claude artifact (and an offline page) can't reach: their characters then
/// show as boxes. The phone apps use the system's CJK fonts.
String _family(String name, int i) => 'SignoCjk-$name-$i';

/// Family names of the bundled pieces, Japanese first for Japanese and
/// Chinese first otherwise (Han on Korean signs and in hanja). Empty off the
/// web.
List<String> cjkFallbackFamilies(String lang) {
  if (!kIsWeb) return const [];
  List<String> of(String name) => [for (var i = 0; i < (cjkFontPieces[name]?.sizes.length ?? 0); i++) _family(name, i)];
  return lang.split('-').first == 'ja' ? [...of('jp'), ...of('sc')] : [...of('sc'), ...of('jp')];
}

/// Registers every bundled piece with the engine. Text laid out before a
/// piece loads is laid out again when it arrives.
Future<void> loadCjkFonts([AssetBundle? bundle]) async {
  if (!kIsWeb) return;
  final assets = bundle ?? rootBundle;
  await Future.wait([
    for (final MapEntry(key: name, value: font) in cjkFontPieces.entries)
      () async {
        final data = await assets.load(font.asset);
        var offset = 0;
        final loads = <Future<void>>[];
        for (final (i, size) in font.sizes.indexed) {
          // A copy with a buffer of its own: the web engine reads the whole
          // buffer behind the data, so a view into the file won't parse.
          final piece = ByteData.sublistView(Uint8List.fromList(data.buffer.asUint8List(data.offsetInBytes + offset, size)));
          offset += size;
          loads.add((FontLoader(_family(name, i))..addFont(Future.value(piece))).load());
        }
        await Future.wait(loads);
      }(),
  ]);
}
