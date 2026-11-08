import 'dart:math' as math;

import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

Quantity mass(double v, {double u = 0, int id = 1}) => u == 0
    ? Quantity.exact(v, Dimension.mass)
    : Quantity.input(
        value: v, dimension: Dimension.mass, id: id, standardUncertainty: u);

Quantity plain(double v, double u, int id) => Quantity.input(
    value: v,
    dimension: Dimension.dimensionless,
    id: id,
    standardUncertainty: u);

void main() {
  group('addition and subtraction', () {
    test('adds values and propagates uncertainty in quadrature', () {
      final z = mass(10, u: 3, id: 1) + mass(20, u: 4, id: 2);
      expect(z.value, closeTo(30, 1e-12));
      expect(z.standardUncertainty, closeTo(5, 1e-12));
      expect(z.dimension, Dimension.mass);
    });

    test('rejects adding different dimensions, naming both', () {
      expect(
        () =>
            Quantity.exact(1, Dimension.mass) +
            Quantity.exact(1, Dimension.length),
        throwsA(isA<DimensionError>()
            .having((e) => e.message, 'message', contains('kg'))
            .having((e) => e.message, 'message', contains('m'))),
      );
    });

    test('rejects subtracting different dimensions', () {
      expect(
        () =>
            Quantity.exact(1, Dimension.mass) -
            Quantity.exact(1, Dimension.time),
        throwsA(isA<DimensionError>()),
      );
    });
  });

  group('multiplication and division', () {
    test('multiplies values and multiplies dimensions', () {
      final z = Quantity.exact(3, Dimension.mass) *
          Quantity.exact(4, Dimension.length);
      expect(z.value, closeTo(12, 1e-12));
      expect(z.dimension, Dimension.mass * Dimension.length);
    });

    test('relative uncertainties add in quadrature on a product', () {
      final z = plain(100, 1, 1) * plain(200, 4, 2);
      expect(z.relativeUncertainty,
          closeTo(math.sqrt(0.01 * 0.01 + 0.02 * 0.02), 1e-12));
    });

    test('divides values and divides dimensions', () {
      final z = Quantity.exact(10, Dimension.mass) /
          Quantity.exact(2, Dimension.length.pow(3));
      expect(z.value, closeTo(5, 1e-12));
      expect(z.dimension, Dimension.mass / Dimension.length.pow(3));
    });

    test('x divided by x is exactly 1 with zero uncertainty', () {
      final x = mass(7, u: 0.5);
      final z = x / x;
      expect(z.value, closeTo(1, 1e-15));
      expect(z.standardUncertainty, closeTo(0, 1e-15));
      expect(z.dimension.isDimensionless, isTrue);
    });

    test('division by exact zero is reported, not returned as infinity', () {
      expect(
        () =>
            Quantity.exact(1, Dimension.mass) /
            Quantity.exact(0, Dimension.mass),
        throwsA(isA<EvaluationError>()
            .having((e) => e.message, 'message', contains('zero'))),
      );
    });
  });

  group('powers', () {
    test('x squared uses the correct derivative 2x, not independence', () {
      final z = plain(3, 0.1, 1).powNum(2);
      expect(z.value, closeTo(9, 1e-12));
      expect(z.standardUncertainty, closeTo(0.6, 1e-12));
    });

    test('x times x agrees with x squared', () {
      final x = plain(3, 0.1, 1);
      expect((x * x).standardUncertainty,
          closeTo(x.powNum(2).standardUncertainty, 1e-12));
    });

    test('square root halves the dimension', () {
      final z = Quantity.exact(4, Dimension.length).powNum(0.5);
      expect(z.value, closeTo(2, 1e-12));
      expect(z.dimension, Dimension.length.pow(0.5));
    });

    test('a dimensionless base accepts a fractional exponent', () {
      expect(Quantity.exact(10000).powNum(0.8).value,
          closeTo(math.pow(10000, 0.8), 1e-6));
    });

    test('negative power of zero is reported', () {
      expect(
          () => Quantity.exact(0).powNum(-1), throwsA(isA<EvaluationError>()));
    });

    test('a quantity exponent must be dimensionless', () {
      expect(
        () => Quantity.exact(2).powQuantity(Quantity.exact(2, Dimension.mass)),
        throwsA(isA<DimensionError>()),
      );
    });

    test('overflow to infinity is reported, not returned', () {
      expect(
        () => Quantity.exact(1e308) * Quantity.exact(1e308),
        throwsA(isA<EvaluationError>()
            .having((e) => e.message, 'message', contains('finite'))),
      );
    });

    test('an uncertain exponent propagates through ln of the base', () {
      // d(2^y)/dy = 2^y ln 2; y = 3 +/- 0.1 -> u = 8 ln2 * 0.1
      final z = Quantity.exact(2).powQuantity(plain(3, 0.1, 1));
      expect(z.value, closeTo(8, 1e-12));
      expect(z.standardUncertainty, closeTo(8 * math.ln2 * 0.1, 1e-12));
    });
  });

  test('unary minus negates the value and keeps the uncertainty', () {
    final z = -mass(5, u: 0.5);
    expect(z.value, closeTo(-5, 1e-12));
    expect(z.standardUncertainty, closeTo(0.5, 1e-12));
  });

  test('relative uncertainty of an exact zero is zero, not NaN', () {
    expect(Quantity.exact(0).relativeUncertainty, 0.0);
  });
}
