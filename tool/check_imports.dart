// Checks every Dart file under lib/ against the layer rules of the
// implementation design (§4). Exits 1 and lists the violations if any.
//   dart run tool/check_imports.dart
import 'dart:io';

import 'import_rules/rules.dart';

void main() {
  final lib = Directory('lib');
  if (!lib.existsSync()) {
    stderr.writeln('Run from the project root (no lib/ here).');
    exit(2);
  }
  final problems = <String>[];
  var checked = 0;
  for (final entity in lib.listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    final path = entity.path.replaceAll('\\', '/').substring('lib/'.length);
    problems.addAll(violations(path, importsOf(entity.readAsStringSync())));
    checked++;
  }
  if (problems.isEmpty) {
    stdout.writeln('Import rules: $checked files, no violations.');
    return;
  }
  problems.forEach(stderr.writeln);
  stderr.writeln('Import rules: ${problems.length} violation(s).');
  exit(1);
}
