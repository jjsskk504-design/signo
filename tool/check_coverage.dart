// Fails the build when core, domain and application code is covered below
// the threshold.  flutter test --coverage && dart run tool/check_coverage.dart
import 'dart:io';

import 'coverage/coverage_gate.dart';

void main(List<String> args) {
  final threshold = args.isEmpty ? 0.95 : double.parse(args.first);
  final file = File('coverage/lcov.info');
  if (!file.existsSync()) {
    stderr.writeln('No coverage/lcov.info: run flutter test --coverage first.');
    exit(2);
  }
  final result = checkCoverage(parseLcov(file.readAsStringSync()), threshold: threshold);
  (result.passed ? stdout : stderr).writeln(result.report);
  if (!result.passed) exit(1);
}
