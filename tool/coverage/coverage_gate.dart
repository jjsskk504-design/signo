// The coverage gate of the implementation design (§10): lines of core,
// domain and application code must be covered together to the threshold.

class LineCount {
  const LineCount({required this.hit, required this.found});

  final int hit;
  final int found;

  @override
  bool operator ==(Object other) => other is LineCount && other.hit == hit && other.found == found;

  @override
  int get hashCode => Object.hash(hit, found);

  @override
  String toString() => '$hit/$found';
}

/// Hit and found lines per source file of an lcov report, counted from its
/// DA lines; paths use forward slashes.
Map<String, LineCount> parseLcov(String lcov) {
  final files = <String, LineCount>{};
  String? file;
  var hit = 0, found = 0;
  for (final raw in lcov.split('\n')) {
    final line = raw.trim();
    if (line.startsWith('SF:')) {
      file = _libPath(line.substring(3));
      hit = 0;
      found = 0;
    } else if (line.startsWith('DA:') && file != null) {
      final count = int.tryParse(line.substring(3).split(',').elementAtOrNull(1) ?? '') ?? 0;
      found++;
      if (count > 0) hit++;
    } else if (line == 'end_of_record' && file != null) {
      final before = files[file];
      files[file] = LineCount(hit: hit + (before?.hit ?? 0), found: found + (before?.found ?? 0));
      file = null;
    }
  }
  return files;
}

/// `lib/…` from a source path, which flutter test writes as an absolute path
/// (Windows or POSIX). The last `/lib/` is the package's: a folder named lib
/// higher up belongs to the machine.
String _libPath(String source) {
  final path = source.replaceAll('\\', '/');
  final at = path.lastIndexOf('/lib/');
  return at < 0 ? path : path.substring(at + 1);
}

final _gated = RegExp(r'^lib/(core/|features/[^/]+/(domain|application)/)');

/// Whether [path] counts toward the gate.
bool isGated(String path) => _gated.hasMatch(path);

class CoverageResult {
  const CoverageResult(this.hit, this.found, this.passed, this.report);

  final int hit;
  final int found;
  final bool passed;
  final String report;
}

CoverageResult checkCoverage(Map<String, LineCount> files, {required double threshold}) {
  final gated = files.entries.where((e) => isGated(e.key)).toList()..sort((a, b) => _ratio(a.value).compareTo(_ratio(b.value)));
  final hit = gated.fold(0, (s, e) => s + e.value.hit);
  final found = gated.fold(0, (s, e) => s + e.value.found);
  final passed = found == 0 || hit / found >= threshold;
  final pct = found == 0 ? 100.0 : 100 * hit / found;
  final lines = [
    'Gated coverage: ${pct.toStringAsFixed(1)}% ($hit/$found lines, needs ${(threshold * 100).toStringAsFixed(0)}%)',
    for (final e in gated.take(10))
      if (e.value.hit < e.value.found) '  ${e.key}: ${e.value}',
  ];
  return CoverageResult(hit, found, passed, lines.join('\n'));
}

double _ratio(LineCount c) => c.found == 0 ? 1 : c.hit / c.found;
