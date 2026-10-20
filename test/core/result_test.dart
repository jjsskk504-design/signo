import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/core/failure.dart';
import 'package:sign_swipe/core/result.dart';

/// [a] and [b] are different objects (built at run time, not const) that
/// compare and hash alike, so they work as set elements and map keys.
void sameValue(Object a, Object b) {
  expect(identical(a, b), isFalse);
  expect(a, b);
  expect(a.hashCode, b.hashCode);
}

void main() {
  group('Result', () {
    test('Ok carries its value', () {
      const Result<int> r = Ok(3);
      expect(r.isOk, isTrue);
      expect(r.valueOrNull, 3);
      expect(r.failureOrNull, isNull);
    });

    test('Err carries its failure', () {
      const Result<int> r = Err(Failure.offline());
      expect(r.isOk, isFalse);
      expect(r.valueOrNull, isNull);
      expect(r.failureOrNull, const Failure.offline());
    });

    test('when picks the branch', () {
      String describe(Result<int> r) => r.when(ok: (v) => 'ok $v', err: (f) => 'err ${f.runtimeType}');
      expect(describe(const Ok(2)), 'ok 2');
      expect(describe(const Err(Failure.quota())), 'err Quota');
    });

    test('map changes the value and keeps a failure', () {
      expect(const Ok(2).map((v) => v * 10), const Ok(20));
      const Result<int> failed = Err(Failure.unsupported('camera'));
      expect(failed.map((v) => v * 10), const Err<int>(Failure.unsupported('camera')));
    });

    test('Ok of null is still Ok', () {
      const Result<int?> r = Ok(null);
      expect(r.isOk, isTrue);
    });

    test('equal results compare equal', () {
      expect(const Ok(1), const Ok(1));
      expect(const Ok(1) == const Ok(2), isFalse);
      expect(const Err<int>(Failure.offline()), const Err<int>(Failure.offline()));
    });

    test('equal results hash alike', () {
      sameValue(Ok(1), Ok(1));
      sameValue(Err<int>(Failure.offline()), Err<int>(Failure.offline()));
    });

    test('results read well in logs', () {
      expect(const Ok(3).toString(), 'Ok(3)');
      expect(const Err<int>(Failure.unsupported('torch')).toString(), startsWith('Err('));
    });
  });

  group('Failure', () {
    test('kinds are told apart and compare by value', () {
      expect(const Failure.offline(), const Failure.offline());
      expect(const Failure.offline() == const Failure.quota(), isFalse);
      expect(const Failure.unsupported('camera'), const Failure.unsupported('camera'));
      expect(const Failure.unsupported('camera') == const Failure.unsupported('torch'), isFalse);
      expect(const Failure.notFound('card:1'), const Failure.notFound('card:1'));
    });

    test('equal failures hash alike, so they work as set and map keys', () {
      sameValue(Failure.offline(), Failure.offline());
      sameValue(Failure.quota(), Failure.quota());
      sameValue(Failure.unsupported('camera'), Failure.unsupported('camera'));
      sameValue(Failure.notFound('card:1'), Failure.notFound('card:1'));
    });

    test('unexpected keeps the cause for logs', () {
      final f = Failure.unexpected(StateError('boom'));
      expect(f, isA<Unexpected>());
      expect((f as Unexpected).cause, isA<StateError>());
      expect(f.toString(), contains('boom'));
    });

    test('a switch over failures is exhaustive', () {
      String name(Failure f) => switch (f) {
            Offline() => 'offline',
            Quota() => 'quota',
            Unsupported(:final feature) => 'unsupported $feature',
            NotFound(:final what) => 'not found $what',
            Unexpected() => 'unexpected',
          };
      expect(name(const Failure.unsupported('torch')), 'unsupported torch');
      expect(name(const Failure.notFound('deck:x')), 'not found deck:x');
    });
  });
}
