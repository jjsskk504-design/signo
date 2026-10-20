// The dependency rules of the hexagonal layout (implementation design §4),
// as pure functions over paths relative to lib/ and import URIs as written.
// tool/check_imports.dart runs them over lib/; test/tool covers them.

/// Where a file sits in the layout.
enum Layer { core, domain, application, ports, adapters, ui, app, legacy, unknown }

class Location {
  const Location(this.layer, [this.feature]);

  final Layer layer;

  /// The feature folder (`features/<feature>/…`), or null outside features.
  final String? feature;

  @override
  bool operator ==(Object other) => other is Location && other.layer == layer && other.feature == feature;

  @override
  int get hashCode => Object.hash(layer, feature);

  @override
  String toString() => feature == null ? layer.name : '$feature/${layer.name}';
}

const appPackage = 'sign_swipe';

const _featureLayers = {
  'domain': Layer.domain,
  'application': Layer.application,
  'ports': Layer.ports,
  'adapters': Layer.adapters,
  'ui': Layer.ui,
};

/// The layer of [libPath] (e.g. `features/study/domain/leitner.dart`).
Location locate(String libPath) {
  final parts = libPath.split('/');
  switch (parts.first) {
    case 'core':
      return const Location(Layer.core);
    case 'app':
      return const Location(Layer.app);
    case 'features':
      if (parts.length < 3) return const Location(Layer.unknown);
      final layer = parts.length > 3 ? _featureLayers[parts[2]] : null;
      return Location(layer ?? Layer.unknown, parts[1]);
    default:
      return const Location(Layer.legacy);
  }
}

/// The lib-relative path [uri] points at when imported from [fromLibPath],
/// or null when it is not a file of this app (dart:, other packages).
String? resolve(String fromLibPath, String uri) {
  if (uri.startsWith('dart:')) return null;
  if (uri.startsWith('package:')) {
    final prefix = 'package:$appPackage/';
    return uri.startsWith(prefix) ? _normalise(uri.substring(prefix.length)) : null;
  }
  final dir = fromLibPath.contains('/') ? fromLibPath.substring(0, fromLibPath.lastIndexOf('/')) : '';
  return _normalise(dir.isEmpty ? uri : '$dir/$uri');
}

String _normalise(String path) {
  final out = <String>[];
  for (final part in path.split('/')) {
    if (part == '..') {
      if (out.isNotEmpty) out.removeLast();
    } else if (part != '.' && part.isNotEmpty) {
      out.add(part);
    }
  }
  return out.join('/');
}

final _directive = RegExp(r'''^\s*(?:import|export)\s+(['"])(.+?)\1([^;]*);''', multiLine: true);
final _conditional = RegExp(r'''if\s*\([^)]*\)\s*(['"])(.+?)\1''');

/// [source] with block comments blanked out (newlines kept), so commented-out
/// imports are not read. Strings are skipped whole — single, double, triple
/// quoted and raw — so `'lib/*.dart'` is not taken for a comment.
String _withoutBlockComments(String source) {
  final out = StringBuffer();
  String? quote; // the delimiter of the string we are in: ' " ''' or """
  var raw = false;
  var i = 0;
  while (i < source.length) {
    final c = source[i];
    final next = i + 1 < source.length ? source[i + 1] : '';
    if (quote != null) {
      if (!raw && c == r'\' && next.isNotEmpty) {
        out.write(c + next);
        i += 2;
      } else if (source.startsWith(quote, i)) {
        out.write(quote);
        i += quote.length;
        quote = null;
      } else {
        out.write(c);
        i++;
      }
    } else if (c == "'" || c == '"') {
      quote = source.startsWith(c * 3, i) ? c * 3 : c;
      raw = i > 0 && source[i - 1] == 'r' && (i < 2 || !RegExp(r'[A-Za-z0-9_$]').hasMatch(source[i - 2]));
      out.write(quote);
      i += quote.length;
    } else if (c == '/' && next == '/') {
      final end = source.indexOf('\n', i);
      final stop = end < 0 ? source.length : end;
      out.write(source.substring(i, stop));
      i = stop;
    } else if (c == '/' && next == '*') {
      final end = source.indexOf('*/', i + 2);
      final stop = end < 0 ? source.length : end + 2;
      out.write(source.substring(i, stop).replaceAll(RegExp(r'[^\n]'), ' '));
      i = stop;
    } else {
      out.write(c);
      i++;
    }
  }
  return out.toString();
}

/// The URIs a Dart source imports or exports, conditional arms included.
List<String> importsOf(String source) {
  final uris = <String>[];
  for (final m in _directive.allMatches(_withoutBlockComments(source))) {
    uris.add(m.group(2)!);
    for (final c in _conditional.allMatches(m.group(3)!)) {
      uris.add(c.group(2)!);
    }
  }
  return uris;
}

/// Dart libraries any layer may use: no I/O, no UI, no platform.
const _pureDart = {'dart:async', 'dart:collection', 'dart:convert', 'dart:core', 'dart:math', 'dart:typed_data'};

/// Packages that are plain Dart helpers, allowed in the pure layers.
const _purePackages = {'meta', 'collection'};

bool _isPure(String uri) {
  if (uri.startsWith('dart:')) return _pureDart.contains(uri);
  final name = uri.substring('package:'.length).split('/').first;
  return _purePackages.contains(name);
}

/// The rule broken by [fromLibPath] importing [uri], or null when allowed.
String? _rule(String fromLibPath, Location from, String uri) {
  final target = resolve(fromLibPath, uri);
  final pureLayer = const {Layer.core, Layer.domain, Layer.application, Layer.ports}.contains(from.layer);
  if (target == null) {
    if (pureLayer && !_isPure(uri)) return '${from.layer.name} is plain Dart: no Flutter, SDKs or platform libraries';
    return null;
  }
  final to = locate(target);
  final sameFeature = to.feature != null && to.feature == from.feature;

  if (to.layer == Layer.legacy) {
    return pureLayer ? '${from.layer.name} may not depend on legacy code outside core/ and features/' : null;
  }
  if (to.layer == Layer.unknown) return 'imports a file that is not in a layer folder';
  if (to.layer == Layer.app && from.layer != Layer.ui) return 'only ui may use the composition root (app/)';

  // Another feature is reached only through its domain and ports.
  if (to.feature != null && from.feature != null && !sameFeature && to.layer != Layer.domain && to.layer != Layer.ports) {
    return 'another feature is reached only through its domain or ports';
  }

  switch (from.layer) {
    case Layer.core:
      return to.layer == Layer.core ? null : 'core may only use core';
    case Layer.domain:
      return {Layer.core, Layer.domain}.contains(to.layer) ? null : 'domain may only use core and domain';
    case Layer.ports:
      return {Layer.core, Layer.domain, Layer.ports}.contains(to.layer) ? null : 'ports may only use core, domain and ports';
    case Layer.application:
      return {Layer.core, Layer.domain, Layer.ports, Layer.application}.contains(to.layer)
          ? null
          : 'application may only use core, domain, ports and application';
    case Layer.adapters:
      return {Layer.core, Layer.domain, Layer.ports, Layer.adapters}.contains(to.layer)
          ? null
          : 'adapters may only use core, domain, ports and their own adapters';
    case Layer.ui:
      return to.layer == Layer.adapters ? 'ui may not use adapters directly; get them from the composition root' : null;
    case Layer.app:
    case Layer.legacy:
    case Layer.unknown:
      return null;
  }
}

/// Messages for every import of [fromLibPath] that breaks a rule.
List<String> violations(String fromLibPath, List<String> imports) {
  final from = locate(fromLibPath);
  if (from.layer == Layer.legacy || from.layer == Layer.app) return const [];
  if (from.layer == Layer.unknown) {
    return ['lib/$fromLibPath: not in a layer folder (features/<feature>/domain|application|ports|adapters|ui/)'];
  }
  return [
    for (final uri in imports)
      if (_rule(fromLibPath, from, uri) case final rule?) 'lib/$fromLibPath ($from) imports $uri: $rule',
  ];
}
