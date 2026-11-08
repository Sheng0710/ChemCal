import 'dart:math' as math;

import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

Quantity plain(double v, {double u = 0, int id = 1}) => u == 0
    ? Quantity.exact(v)
    : Quantity.input(
        value: v,
        dimension: Dimension.dimensionless,
        id: id,
        standardUncertainty: u);

void main() {
  group('sqrt', () {
    test('halves the dimension and applies the right derivative', () {
      final x = Quantity.input(
          value: 4,
          dimension: Dimension.length,
          id: 1,
          standardUncertainty: 0.1);
      final z = qSqrt(x);
      expect(z.value, closeTo(2, 1e-12));
      expect(z.standardUncertainty, closeTo(0.025, 1e-12));
      expect(z.dimension, Dimension.length.pow(0.5));
    });

    test('rejects a negative argument by name', () {
      expect(
          () => qSqrt(plain(-1)),
          throwsA(isA<EvaluationError>()
              .having((e) => e.message, 'message', contains('sqrt'))));
    });
  });

  group('ln', () {
    test('requires a dimensionless argument', () {
      expect(
          () => qLn(Quantity.exact(2, Dimension.mass)),
          throwsA(isA<DimensionError>()
              .having((e) => e.message, 'message', contains('ln'))));
    });

    test('derivative is 1/x', () {
      final x = plain(5, u: 0.1);
      expect(qLn(x).value, closeTo(math.log(5), 1e-12));
      expect(qLn(x).standardUncertainty, closeTo(0.1 / 5, 1e-12));
    });

    test('rejects zero and negative arguments', () {
      expect(() => qLn(plain(0)), throwsA(isA<EvaluationError>()));
      expect(() => qLn(plain(-1)), throwsA(isA<EvaluationError>()));
    });
  });

  test('log10 derivative is 1/(x ln 10)', () {
    final x = plain(100, u: 1);
    expect(qLog10(x).value, closeTo(2, 1e-12));
    expect(qLog10(x).standardUncertainty,
        closeTo(1 / (100 * math.ln10), 1e-12));
  });

  test('exp derivative is exp(x) and the argument must be dimensionless', () {
    final x = plain(1, u: 0.01);
    expect(qExp(x).value, closeTo(math.e, 1e-12));
    expect(qExp(x).standardUncertainty, closeTo(math.e * 0.01, 1e-12));
    expect(() => qExp(Quantity.exact(1, Dimension.temperature)),
        throwsA(isA<DimensionError>()));
  });

  test('abs keeps the dimension and the magnitude of the uncertainty', () {
    final x = Quantity.input(
        value: -3, dimension: Dimension.mass, id: 1, standardUncertainty: 0.2);
    final z = qAbs(x);
    expect(z.value, closeTo(3, 1e-12));
    expect(z.standardUncertainty, closeTo(0.2, 1e-12));
    expect(z.dimension, Dimension.mass);
  });

  group('trigonometry', () {
    test('sin derivative is cos', () {
      final x = plain(0, u: 0.01);
      expect(qSin(x).value, closeTo(0, 1e-12));
      expect(qSin(x).standardUncertainty, closeTo(0.01, 1e-12));
    });

    test('cos derivative is -sin, and uncertainty stays positive', () {
      final x = plain(math.pi / 2, u: 0.01);
      expect(qCos(x).value, closeTo(0, 1e-12));
      expect(qCos(x).standardUncertainty, closeTo(0.01, 1e-12));
    });

    test('tan is rejected at its pole', () {
      expect(() => qTan(plain(math.pi / 2)), throwsA(isA<EvaluationError>()));
    });

    test('asin rejects arguments outside [-1, 1]', () {
      expect(() => qAsin(plain(1.5)), throwsA(isA<EvaluationError>()));
      expect(() => qAcos(plain(-1.5)), throwsA(isA<EvaluationError>()));
    });

    test('trigonometric arguments must be dimensionless', () {
      expect(() => qSin(Quantity.exact(1, Dimension.length)),
          throwsA(isA<DimensionError>()));
    });

    test('hyperbolic functions have the right values and derivatives', () {
      final x = plain(0.5, u: 0.01);
      expect(qSinh(x).value, closeTo(0.5210953054937474, 1e-12));
      expect(qCosh(x).standardUncertainty,
          closeTo(0.5210953054937474 * 0.01, 1e-12));
      final t = 0.46211715726000974;
      expect(qTanh(x).value, closeTo(t, 1e-12));
      expect(qTanh(x).standardUncertainty, closeTo((1 - t * t) * 0.01, 1e-12));
    });
  });

  group('min and max', () {
    test('select the smaller or larger value with its own gradient', () {
      final a = plain(3, u: 0.3, id: 1);
      final b = plain(5, u: 0.5, id: 2);
      expect(qMin(a, b).value, closeTo(3, 1e-12));
      expect(qMin(a, b).standardUncertainty, closeTo(0.3, 1e-12));
      expect(qMax(a, b).value, closeTo(5, 1e-12));
      expect(qMax(a, b).standardUncertainty, closeTo(0.5, 1e-12));
    });

    test('require matching dimensions', () {
      expect(
          () => qMin(Quantity.exact(1, Dimension.mass),
              Quantity.exact(1, Dimension.length)),
          throwsA(isA<DimensionError>()));
    });
  });

  group('rounding', () {
    test('floor, ceil and round discard the uncertainty, which is correct',
        () {
      // A step function has zero derivative almost everywhere.
      final x = plain(2.7, u: 0.1);
      expect(qFloor(x).value, closeTo(2, 1e-12));
      expect(qCeil(x).value, closeTo(3, 1e-12));
      expect(qRound(x).value, closeTo(3, 1e-12));
      expect(qRound(x).standardUncertainty, 0.0);
    });

    test('require a dimensionless argument', () {
      expect(() => qRound(Quantity.exact(1, Dimension.mass)),
          throwsA(isA<DimensionError>()));
    });
  });
}
