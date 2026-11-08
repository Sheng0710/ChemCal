import 'dart:math' as math;

import 'package:meta/meta.dart';

import 'dimension.dart';
import 'errors.dart';
import 'gradient.dart';

/// A physical quantity: a magnitude in SI base units, its dimension, and
/// the forward-mode gradient used to report uncertainty.
///
/// Values are always SI base units internally. Display units convert only
/// at the edges of the engine, which removes the class of bug where a
/// number's unit depends on where it came from.
@immutable
class Quantity {
  const Quantity({
    required this.value,
    required this.dimension,
    required this.gradient,
  });

  /// A value with no uncertainty.
  factory Quantity.exact(
    double value, [
    Dimension dimension = Dimension.dimensionless,
  ]) =>
      Quantity(value: value, dimension: dimension, gradient: Gradient.exact());

  /// An independent input carrying its own standard uncertainty.
  factory Quantity.input({
    required double value,
    required Dimension dimension,
    required int id,
    required double standardUncertainty,
  }) =>
      Quantity(
        value: value,
        dimension: dimension,
        gradient: Gradient.input(id, standardUncertainty),
      );

  final double value;
  final Dimension dimension;
  final Gradient gradient;

  double get standardUncertainty => gradient.standardUncertainty;

  /// Uncertainty as a fraction of the value; zero when the value is zero.
  double get relativeUncertainty {
    if (value == 0) return 0;
    return standardUncertainty / value.abs();
  }

  /// Throws [EvaluationError] when the magnitude is not finite, so a NaN or
  /// an overflow is reported rather than flowing into a result a user would
  /// read as real.
  void checkFinite(String context) {
    if (value.isNaN) {
      throw EvaluationError('$context produced a value that is not a number');
    }
    if (value.isInfinite) {
      throw EvaluationError('$context produced a value that is not finite');
    }
  }

  Quantity operator +(Quantity other) {
    _requireSameDimension(other, 'add', 'to');
    return Quantity(
      value: value + other.value,
      dimension: dimension,
      gradient: Gradient.linear(1, gradient, 1, other.gradient),
    )..checkFinite('addition');
  }

  Quantity operator -(Quantity other) {
    _requireSameDimension(other, 'subtract', 'from');
    return Quantity(
      value: value - other.value,
      dimension: dimension,
      gradient: Gradient.linear(1, gradient, -1, other.gradient),
    )..checkFinite('subtraction');
  }

  Quantity operator *(Quantity other) => Quantity(
        value: value * other.value,
        dimension: dimension * other.dimension,
        // d(xy) = y dx + x dy
        gradient: Gradient.linear(other.value, gradient, value, other.gradient),
      )..checkFinite('multiplication');

  Quantity operator /(Quantity other) {
    if (other.value == 0) {
      throw const EvaluationError('division by zero');
    }
    final inv = 1 / other.value;
    return Quantity(
      value: value * inv,
      dimension: dimension / other.dimension,
      // d(x/y) = dx/y - x dy / y^2
      gradient:
          Gradient.linear(inv, gradient, -value * inv * inv, other.gradient),
    )..checkFinite('division');
  }

  Quantity operator -() => Quantity(
        value: -value,
        dimension: dimension,
        gradient: gradient.chain(-1),
      );

  /// Raises this quantity to a constant [exponent].
  Quantity powNum(num exponent) {
    final newDimension = dimension.pow(exponent);
    if (value == 0 && exponent < 0) {
      throw EvaluationError(
          'cannot raise zero to the negative power $exponent');
    }
    if (value < 0 && exponent != exponent.truncate()) {
      throw EvaluationError(
        'cannot raise the negative value $value to the fractional power '
        '$exponent',
      );
    }
    if (value == 0 && exponent > 0 && exponent < 1 && !gradient.isExact) {
      // The slope of x^n for 0 < n < 1 is infinite at zero; see qSqrt.
      throw EvaluationError(
        'the uncertainty of a power $exponent is undefined at zero; the base '
        'must be clearly positive',
      );
    }
    final result = math.pow(value, exponent).toDouble();
    // d(x^n) = n x^(n-1) dx
    final derivative = value == 0
        ? (exponent == 1 ? 1.0 : 0.0)
        : exponent.toDouble() * result / value;
    return Quantity(
      value: result,
      dimension: newDimension,
      gradient: gradient.chain(derivative),
    )..checkFinite('exponentiation');
  }

  /// Raises this quantity to a quantity [exponent]. The exponent must be
  /// dimensionless; an uncertain exponent also needs a dimensionless,
  /// positive base, because a varying exponent on a dimensional base has
  /// no consistent dimension.
  Quantity powQuantity(Quantity exponent) {
    if (!exponent.dimension.isDimensionless) {
      throw DimensionError(
        'an exponent must be dimensionless, but it has dimension '
        '${exponent.dimension.symbolic}',
      );
    }
    if (exponent.gradient.isExact) return powNum(exponent.value);
    if (!dimension.isDimensionless) {
      throw DimensionError(
        'cannot raise the dimensional quantity ${dimension.symbolic} to an '
        'uncertain exponent',
      );
    }
    if (value <= 0) {
      throw EvaluationError(
        'cannot raise the non-positive value $value to an uncertain exponent',
      );
    }
    final result = math.pow(value, exponent.value).toDouble();
    // d(x^y) = y x^(y-1) dx + x^y ln(x) dy
    return Quantity(
      value: result,
      dimension: Dimension.dimensionless,
      gradient: Gradient.linear(
        exponent.value * result / value,
        gradient,
        result * math.log(value),
        exponent.gradient,
      ),
    )..checkFinite('exponentiation');
  }

  void _requireSameDimension(Quantity other, String verb, String preposition) {
    if (dimension != other.dimension) {
      throw DimensionError(
        'cannot $verb ${other.dimension.symbolic} $preposition '
        '${dimension.symbolic}: both terms must have the same dimension',
      );
    }
  }

  @override
  String toString() =>
      'Quantity($value ± $standardUncertainty ${dimension.symbolic})';
}
