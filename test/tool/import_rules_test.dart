import 'package:flutter_test/flutter_test.dart';

import '../../tool/import_rules/rules.dart';

/// Violations of one file's imports, paths relative to lib/.
List<String> check(String file, List<String> imports) => violations(file, imports);

void main() {
  group('locate', () {
    test('finds the layer and feature of a file', () {
      expect(locate('core/clock.dart'), const Location(Layer.core));
      expect(locate('features/study/domain/leitner.dart'), const Location(Layer.domain, 'study'));
      expect(locate('features/scan/adapters/web/tesseract.dart'), const Location(Layer.adapters, 'scan'));
      expect(locate('app/di/ports.dart'), const Location(Layer.app));
    });

    test('code outside the new layout is legacy', () {
      expect(locate('models/deck.dart').layer, Layer.legacy);
      expect(locate('main.dart').layer, Layer.legacy);
    });

    test('a file directly under a feature has no layer', () {
      expect(locate('features/study/helpers.dart').layer, Layer.unknown);
    });
  });

  group('resolve', () {
    test('package imports of this app become lib paths', () {
      expect(resolve('core/clock.dart', 'package:sign_swipe/core/result.dart'), 'core/result.dart');
    });

    test('relative imports are resolved against the importing file', () {
      expect(resolve('features/study/domain/leitner.dart', '../../../core/clock.dart'), 'core/clock.dart');
      expect(resolve('features/study/domain/leitner.dart', 'progress.dart'), 'features/study/domain/progress.dart');
    });

    test('dart: and other packages are not app files', () {
      expect(resolve('core/clock.dart', 'dart:math'), isNull);
      expect(resolve('core/clock.dart', 'package:flutter/material.dart'), isNull);
    });
  });

  group('importsOf', () {
    test('reads imports, exports and both arms of a conditional import', () {
      const source = '''
import 'dart:async';
import "package:flutter/material.dart" show Widget;
export 'src/a.dart';
import 'stub.dart' if (dart.library.io) 'io.dart' if (dart.library.js_interop) 'web.dart';
// import 'commented.dart';
''';
      expect(importsOf(source), ['dart:async', 'package:flutter/material.dart', 'src/a.dart', 'stub.dart', 'io.dart', 'web.dart']);
    });
  });

  group('importsOf and comments', () {
    test('ignores imports inside block comments, keeps the ones after', () {
      const source = '''
/*
import 'package:flutter/material.dart';
*/
/* import 'dart:io'; */ import 'dart:math';
import 'dart:async';
''';
      expect(importsOf(source), ['dart:math', 'dart:async']);
    });

    test('raw strings ending in a backslash and triple-quoted strings keep quotes in step', () {
      const source = r"""
import 'dart:async';
final slash = r'\';
const text = '''don't /* stop */ here''';
/* import 'dart:io'; */
import 'dart:math';
""";
      expect(importsOf(source), ['dart:async', 'dart:math']);
    });

    test('a slash-star inside a string is not a comment', () {
      const source = '''
import 'dart:async';
const glob = 'lib/*.dart';
import 'dart:math';
''';
      expect(importsOf(source), ['dart:async', 'dart:math']);
    });
  });

  group('core', () {
    test('may use pure Dart libraries', () {
      expect(check('core/clock.dart', ['dart:async', 'dart:math', 'package:meta/meta.dart', 'result.dart']), isEmpty);
    });

    test('may not use Flutter, platform libraries or legacy code', () {
      expect(check('core/clock.dart', ['package:flutter/foundation.dart']), hasLength(1));
      expect(check('core/clock.dart', ['dart:io']), hasLength(1));
      expect(check('core/clock.dart', ['dart:ui']), hasLength(1));
      expect(check('core/clock.dart', ['dart:js_interop']), hasLength(1));
      expect(check('core/clock.dart', ['package:sign_swipe/models/deck.dart']), hasLength(1));
      expect(check('core/clock.dart', ['package:sign_swipe/features/study/domain/x.dart']), hasLength(1));
    });
  });

  group('domain', () {
    const file = 'features/study/domain/leitner.dart';

    test('may use core, its own domain and other features’ domain', () {
      expect(check(file, ['../../../core/clock.dart', 'progress.dart', '../../catalog/domain/sign_card.dart']), isEmpty);
    });

    test('may not reach ports, application, adapters, ui, packages or legacy', () {
      expect(check(file, ['../ports/progress_store.dart']), hasLength(1));
      expect(check(file, ['../application/answer_card.dart']), hasLength(1));
      expect(check(file, ['../adapters/drift_store.dart']), hasLength(1));
      expect(check(file, ['../ui/swipe_page.dart']), hasLength(1));
      expect(check(file, ['package:flutter_riverpod/flutter_riverpod.dart']), hasLength(1));
      expect(check(file, ['package:sign_swipe/models/card_progress.dart']), hasLength(1));
    });
  });

  group('application', () {
    const file = 'features/study/application/answer_card.dart';

    test('may use core, domain and ports', () {
      expect(
          check(file, [
            '../../../core/result.dart',
            '../domain/leitner.dart',
            '../ports/progress_store.dart',
            '../../catalog/ports/content_catalog.dart'
          ]),
          isEmpty);
    });

    test('may not use adapters, ui, Riverpod or Flutter', () {
      expect(check(file, ['../adapters/drift_store.dart']), hasLength(1));
      expect(check(file, ['../ui/swipe_page.dart']), hasLength(1));
      expect(check(file, ['package:flutter_riverpod/flutter_riverpod.dart']), hasLength(1));
      expect(check(file, ['package:flutter/widgets.dart']), hasLength(1));
    });
  });

  group('ports', () {
    const file = 'features/study/ports/progress_store.dart';

    test('may use core and domain', () {
      expect(check(file, ['../../../core/result.dart', '../domain/progress.dart']), isEmpty);
    });

    test('may not use application, adapters or implementation packages', () {
      expect(check(file, ['../application/answer_card.dart']), hasLength(1));
      expect(check(file, ['../adapters/drift_store.dart']), hasLength(1));
      expect(check(file, ['package:drift/drift.dart']), hasLength(1));
    });
  });

  group('adapters', () {
    const file = 'features/study/adapters/drift_progress_store.dart';

    test('may use ports, domain, core, SDKs, their own feature’s adapters and legacy code', () {
      expect(
        check(file, [
          'package:drift/drift.dart',
          'dart:io',
          '../ports/progress_store.dart',
          '../domain/progress.dart',
          'drift_tables.dart',
          'package:sign_swipe/data/progress_repository.dart'
        ]),
        isEmpty,
      );
    });

    test('may not use ui, application or another feature’s adapters', () {
      expect(check(file, ['../ui/swipe_page.dart']), hasLength(1));
      expect(check(file, ['../application/answer_card.dart']), hasLength(1));
      expect(check(file, ['../../scan/adapters/mlkit.dart']), hasLength(1));
    });
  });

  group('ui', () {
    const file = 'features/study/ui/swipe_page.dart';

    test('may use Flutter, application, domain, ports, the composition root and legacy widgets', () {
      expect(
        check(file, [
          'package:flutter/material.dart',
          'package:flutter_riverpod/flutter_riverpod.dart',
          '../application/answer_card.dart',
          '../domain/leitner.dart',
          '../../../app/di/ports.dart',
          'package:sign_swipe/ui/theme.dart'
        ]),
        isEmpty,
      );
    });

    test('may not use adapters directly or another feature’s ui or application', () {
      expect(check(file, ['../adapters/drift_progress_store.dart']), hasLength(1));
      expect(check(file, ['../../scan/ui/scan_page.dart']), hasLength(1));
      expect(check(file, ['../../scan/application/read_photo.dart']), hasLength(1));
    });
  });

  group('other places', () {
    test('the composition root may use anything', () {
      expect(
          check(
              'app/di/ports.dart', ['../../features/study/adapters/drift_progress_store.dart', 'package:firebase_core/firebase_core.dart']),
          isEmpty);
    });

    test('legacy code is not checked yet', () {
      expect(check('ui/screens/home_screen.dart', ['../../features/study/adapters/x.dart', 'dart:io']), isEmpty);
    });

    test('a file with no layer is reported once', () {
      expect(check('features/study/helpers.dart', ['dart:math']), hasLength(1));
    });

    test('a message names the file, the import and the rule', () {
      final message = check('features/study/domain/leitner.dart', ['package:flutter/widgets.dart']).single;
      expect(message, contains('features/study/domain/leitner.dart'));
      expect(message, contains('package:flutter/widgets.dart'));
      expect(message, contains('domain'));
    });
  });
}
