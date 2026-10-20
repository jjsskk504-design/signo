import 'package:flutter_test/flutter_test.dart';

import '../../tool/coverage/coverage_gate.dart';

const _lcov = '''
SF:lib/core/clock.dart
DA:1,1
DA:2,1
DA:3,0
LF:3
LH:2
end_of_record
SF:lib\\features\\study\\domain\\leitner.dart
DA:1,4
DA:2,1
end_of_record
SF:lib/ui/home.dart
DA:1,0
DA:2,0
end_of_record
''';

void main() {
  group('parseLcov', () {
    test('counts hit and found lines per file, from DA lines', () {
      final files = parseLcov(_lcov);
      expect(files['lib/core/clock.dart'], const LineCount(hit: 2, found: 3));
      expect(files['lib/ui/home.dart'], const LineCount(hit: 0, found: 2));
    });

    test('normalises Windows paths', () {
      expect(parseLcov(_lcov).keys, contains('lib/features/study/domain/leitner.dart'));
    });

    test('absolute paths (as flutter test writes them) become lib/ paths', () {
      const lcov = 'SF:C:\\Users\\me\\My App (2026)\\lib\\core\\clock.dart\nDA:1,1\nend_of_record\n'
          'SF:/home/runner/work/app/app/lib/features/study/domain/leitner.dart\nDA:1,0\nend_of_record\n';
      expect(parseLcov(lcov).keys, ['lib/core/clock.dart', 'lib/features/study/domain/leitner.dart']);
    });

    test('a folder named lib above the project does not confuse the path', () {
      const lcov = 'SF:/srv/lib/projects/app/lib/core/clock.dart\nDA:1,1\nend_of_record\n';
      expect(parseLcov(lcov).keys, ['lib/core/clock.dart']);
    });

    test('a file listed twice (merged reports) counts each line once, hit if hit anywhere', () {
      const lcov = 'SF:lib/core/a.dart\nDA:1,1\nDA:2,0\nend_of_record\n'
          'SF:lib/core/a.dart\nDA:1,0\nDA:2,3\nend_of_record\n';
      expect(parseLcov(lcov)['lib/core/a.dart'], const LineCount(hit: 2, found: 2));
    });

    test('empty input gives no files', () {
      expect(parseLcov(''), isEmpty);
    });
  });

  group('gated', () {
    test('core, domain and application files are gated; the rest is not', () {
      expect(isGated('lib/core/clock.dart'), isTrue);
      expect(isGated('lib/features/study/domain/leitner.dart'), isTrue);
      expect(isGated('lib/features/study/application/answer_card.dart'), isTrue);
      expect(isGated('lib/features/study/adapters/drift.dart'), isFalse);
      expect(isGated('lib/features/study/ui/page.dart'), isFalse);
      expect(isGated('lib/ui/home.dart'), isFalse);
    });
  });

  group('parseThreshold', () {
    test('takes a share between 0 and 1, 0.95 by default', () {
      expect(parseThreshold([]), 0.95);
      expect(parseThreshold(['0.9']), 0.9);
      expect(parseThreshold(['1']), 1.0);
    });

    test('refuses a percentage, a negative or a non-number', () {
      expect(() => parseThreshold(['95']), throwsFormatException);
      expect(() => parseThreshold(['-0.1']), throwsFormatException);
      expect(() => parseThreshold(['0']), throwsFormatException);
      expect(() => parseThreshold(['high']), throwsFormatException);
    });
  });

  group('check', () {
    test('passes when the gated lines reach the threshold together', () {
      final r = checkCoverage(parseLcov(_lcov), threshold: 0.8);
      expect(r.hit, 4);
      expect(r.found, 5);
      expect(r.passed, isTrue);
    });

    test('fails below the threshold and names the weakest files', () {
      final r = checkCoverage(parseLcov(_lcov), threshold: 0.95);
      expect(r.passed, isFalse);
      expect(r.report, contains('lib/core/clock.dart'));
      expect(r.report, isNot(contains('lib/ui/home.dart')));
    });

    test('with nothing gated yet, there is nothing to fail', () {
      final r = checkCoverage(parseLcov('SF:lib/ui/a.dart\nDA:1,0\nend_of_record\n'), threshold: 0.95);
      expect(r.found, 0);
      expect(r.passed, isTrue);
    });
  });
}
