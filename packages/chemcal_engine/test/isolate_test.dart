import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

/// Isolates [unknown], then evaluates the result with plain numbers.
double solved(String equation, String unknown, Map<String, double> values) {
  final expr = isolate(parseEquation(equation), unknown);
  expect(expr, isNotNull, reason: 'could not isolate $unknown');
  return evaluate(expr!, {
    for (final e in values.entries) e.key: Quantity.exact(e.value),
  }).value;
}

void main() {
  test('an unknown already alone on the left', () {
    expect(solved('y = a + b', 'y', {'a': 2, 'b': 3}), 5);
  });

  test('an unknown alone on the right', () {
    expect(solved('a + b = y', 'y', {'a': 2, 'b': 3}), 5);
  });

  test('through addition and subtraction on either side', () {
    expect(solved('y = a + x', 'x', {'y': 10, 'a': 3}), 7);
    expect(solved('y = x - a', 'x', {'y': 10, 'a': 3}), 13);
    expect(solved('y = a - x', 'x', {'y': 10, 'a': 3}), -7);
  });

  test('through multiplication and division on either side', () {
    expect(solved('y = a * x', 'x', {'y': 12, 'a': 3}), 4);
    expect(solved('y = x / a', 'x', {'y': 4, 'a': 3}), 12);
    expect(solved('y = a / x', 'x', {'y': 4, 'a': 12}), 3);
  });

  test('through a power, returning the principal root', () {
    expect(solved('y = x ^ 2', 'x', {'y': 9}), closeTo(3, 1e-12));
    expect(solved('y = a ^ x', 'x', {'y': 8, 'a': 2}), closeTo(3, 1e-12));
  });

  test('through invertible functions', () {
    expect(solved('y = sqrt(x)', 'x', {'y': 3}), closeTo(9, 1e-12));
    expect(solved('y = exp(x)', 'x', {'y': 1}), closeTo(0, 1e-12));
    expect(solved('y = ln(x)', 'x', {'y': 0}), closeTo(1, 1e-12));
    expect(solved('y = log10(x)', 'x', {'y': 2}), closeTo(100, 1e-12));
  });

  test('through unary minus', () {
    expect(solved('y = -x', 'x', {'y': 4}), -4);
  });

  test('the ideal gas law for every variable', () {
    const eq = 'P * V = n * R * T';
    const values = {'P': 101325.0, 'V': 0.0224, 'n': 1.0, 'T': 273.15};
    for (final unknown in ['P', 'V', 'n', 'T']) {
      final known = Map.of(values)..remove(unknown);
      expect(
        solved(eq, unknown, known),
        closeTo(values[unknown]!, values[unknown]! * 2e-3),
        reason: unknown,
      );
    }
  });

  test('returns null when the unknown appears twice', () {
    expect(isolate(parseEquation('1/sqrt(f) = 2 * log10(a + b/sqrt(f))'), 'f'),
        isNull);
  });

  test('returns null through a non-invertible function', () {
    expect(isolate(parseEquation('y = sin(x)'), 'x'), isNull);
    expect(isolate(parseEquation('y = max(x, a)'), 'x'), isNull);
  });

  test('returns null when the unknown is absent', () {
    expect(isolate(parseEquation('y = a + b'), 'x'), isNull);
  });
}
