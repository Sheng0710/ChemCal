import 'dart:math' as math;

import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

void main() {
  test('finds a simple root to full precision', () {
    expect(brent((x) => x * x - 2, 0, 2), closeTo(math.sqrt2, 1e-12));
  });

  test('accepts the bracket in either order', () {
    expect(brent((x) => x - 1, 5, -5), closeTo(1, 1e-12));
  });

  test('returns an endpoint that is itself a root', () {
    expect(brent((x) => x - 3, 3, 10), 3);
  });

  test('refuses a bracket with no sign change', () {
    expect(
      () => brent((x) => x * x + 1, -1, 1),
      throwsA(isA<SolverError>()
          .having((e) => e.message, 'message', contains('sign'))),
    );
  });

  test('refuses a function that is not finite in the bracket', () {
    expect(() => brent((x) => double.nan, 0, 1), throwsA(isA<SolverError>()));
  });

  test('findBracket locates a root far from the guess', () {
    final (a, b) = findBracket((x) => x - 1e6, 1);
    expect(a <= 1e6 && 1e6 <= b, isTrue);
  });

  test('findBracket locates a negative root', () {
    final (a, b) = findBracket((x) => x + 50, 1);
    expect(a <= -50 && -50 <= b, isTrue);
  });

  test('findBracket survives regions where the function throws', () {
    // ln is undefined for x <= 0; the root is at x = 1.
    double f(double x) {
      if (x <= 0) throw const EvaluationError('ln of non-positive value');
      return math.log(x);
    }

    final (a, b) = findBracket(f, 0.001);
    expect(brent(f, a, b), closeTo(1, 1e-12));
  });

  test('findBracket reports a function with no root at all', () {
    expect(
      () => findBracket((x) => x * x + 1, 1),
      throwsA(isA<SolverError>()
          .having((e) => e.message, 'message', contains('no solution'))),
    );
  });
}
