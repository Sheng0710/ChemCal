import 'dart:math' as math;

import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

void main() {
  test('an exact value has zero uncertainty', () {
    expect(Gradient.exact().standardUncertainty, 0.0);
    expect(Gradient.exact().isExact, isTrue);
  });

  test('an input reports its own standard uncertainty', () {
    final g = Gradient.input(1, 0.5);
    expect(g.standardUncertainty, closeTo(0.5, 1e-15));
    expect(g.isExact, isFalse);
  });

  test('independent inputs add in quadrature', () {
    final z = Gradient.linear(1, Gradient.input(1, 3), 1, Gradient.input(2, 4));
    expect(z.standardUncertainty, closeTo(5.0, 1e-12));
  });

  test('subtracting independent inputs also adds in quadrature', () {
    final z =
        Gradient.linear(1, Gradient.input(1, 3), -1, Gradient.input(2, 4));
    expect(z.standardUncertainty, closeTo(5.0, 1e-12));
  });

  test('the same input cancels itself exactly, not in quadrature', () {
    // Per-operation error rules would wrongly report u*sqrt(2) for x - x.
    final x = Gradient.input(1, 3);
    final z = Gradient.linear(1, x, -1, x);
    expect(z.standardUncertainty, closeTo(0.0, 1e-15));
  });

  test('the same input reinforces when added, not in quadrature', () {
    final x = Gradient.input(1, 3);
    final z = Gradient.linear(1, x, 1, x);
    expect(z.standardUncertainty, closeTo(6.0, 1e-12));
    expect(z.standardUncertainty, isNot(closeTo(3 * math.sqrt2, 1e-6)));
  });

  test('chain rule scales every term', () {
    expect(Gradient.input(1, 0.2).chain(10).standardUncertainty,
        closeTo(2.0, 1e-12));
  });

  test('chaining by zero makes the result exact', () {
    expect(Gradient.input(1, 0.2).chain(0).standardUncertainty, 0.0);
  });

  test('terms are not mutable from outside', () {
    final g = Gradient.input(1, 0.5);
    expect(() => g.terms[2] = 1.0, throwsUnsupportedError);
  });
}
