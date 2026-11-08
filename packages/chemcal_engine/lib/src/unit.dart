import 'dart:math' as math;

import 'package:meta/meta.dart';

import 'dimension.dart';
import 'errors.dart';
import 'quantity.dart';

/// A display unit: a scale factor into SI base units, plus an optional
/// additive offset for affine scales such as degrees Celsius.
///
/// Affine units are deliberately crippled: they convert values at the
/// boundary of the engine and nothing else. They cannot be multiplied,
/// divided or raised to a power, because `degC^2` and `kJ/(kg*degC)` have
/// no consistent meaning — the second is really `kJ/(kg*ΔdegC)`. Mixing
/// absolute temperatures with temperature differences is the most common
/// silent error in engineering calculators, so the type system refuses it
/// rather than guessing.
@immutable
class Unit {
  const Unit({
    required this.symbol,
    required this.dimension,
    required this.factor,
    this.offset = 0,
    this.isDelta = false,
  });

  final String symbol;
  final Dimension dimension;

  /// Multiply a display value by this to reach SI magnitude.
  final double factor;

  /// Added after scaling to reach SI magnitude. Non-zero only for affine
  /// scales such as degrees Celsius and Fahrenheit.
  final double offset;

  /// True when this unit measures a *difference* on an affine scale.
  /// A delta unit has no offset and may be combined freely.
  final bool isDelta;

  bool get isAffine => offset != 0;

  double toSi(double displayValue) => displayValue * factor + offset;

  double fromSi(double siValue) => (siValue - offset) / factor;

  /// Converts an uncertainty expressed in this unit into SI.
  ///
  /// Only the factor applies. An offset shifts the origin of the scale and
  /// has no effect on the width of an interval: 25 ± 1 °C is 298.15 ± 1 K.
  double uncertaintyToSi(double displayUncertainty) =>
      displayUncertainty * factor.abs();

  /// Builds a [Quantity] in SI base units from a value expressed in this
  /// unit, converting the uncertainty consistently.
  Quantity toQuantity(
    double displayValue, {
    int? id,
    double displayUncertainty = 0,
  }) {
    final siValue = toSi(displayValue);
    if (id == null || displayUncertainty == 0) {
      return Quantity.exact(siValue, dimension);
    }
    return Quantity.input(
      value: siValue,
      dimension: dimension,
      id: id,
      standardUncertainty: uncertaintyToSi(displayUncertainty),
    );
  }

  void _requireCombinable(String verb) {
    if (isAffine) {
      throw UnitError(
        'cannot $verb the affine unit $symbol: it measures a position on a '
        'scale, not a magnitude. Use the difference unit Δ$symbol instead.',
      );
    }
  }

  Unit operator *(Unit other) {
    _requireCombinable('multiply');
    other._requireCombinable('multiply by');
    return Unit(
      symbol: '$symbol·${other.symbol}',
      dimension: dimension * other.dimension,
      factor: factor * other.factor,
      isDelta: isDelta || other.isDelta,
    );
  }

  Unit operator /(Unit other) {
    _requireCombinable('divide');
    other._requireCombinable('divide by');
    return Unit(
      symbol: '$symbol/${other.symbol}',
      dimension: dimension / other.dimension,
      factor: factor / other.factor,
      isDelta: isDelta || other.isDelta,
    );
  }

  Unit pow(num exponent) {
    _requireCombinable('raise');
    return Unit(
      symbol: '$symbol^$exponent',
      dimension: dimension.pow(exponent),
      factor: _powDouble(factor, exponent),
      isDelta: isDelta,
    );
  }

  /// Integer exponents up to 8 use repeated multiplication so that `km^3`
  /// yields exactly 1e9 rather than a value one bit off, which keeps unit
  /// round-trips exact for the cases engineers actually type.
  static double _powDouble(double base, num exponent) {
    if (exponent == exponent.truncate() && exponent.abs() <= 8) {
      var result = 1.0;
      final n = exponent.truncate().abs();
      for (var i = 0; i < n; i++) {
        result *= base;
      }
      return exponent < 0 ? 1 / result : result;
    }
    if (base < 0) {
      throw UnitError(
        'cannot raise the negative conversion factor $base to the power '
        '$exponent',
      );
    }
    return math.pow(base, exponent).toDouble();
  }

  static const Unit one = Unit(
    symbol: '1',
    dimension: Dimension.dimensionless,
    factor: 1,
  );

  static const Unit kelvin = Unit(
    symbol: 'K',
    dimension: Dimension.temperature,
    factor: 1,
  );

  static const Unit celsius = Unit(
    symbol: '°C',
    dimension: Dimension.temperature,
    factor: 1,
    offset: 273.15,
  );

  static const Unit fahrenheit = Unit(
    symbol: '°F',
    dimension: Dimension.temperature,
    factor: 5 / 9,
    offset: 273.15 - 32 * 5 / 9,
  );

  static const Unit deltaKelvin = Unit(
    symbol: 'ΔK',
    dimension: Dimension.temperature,
    factor: 1,
    isDelta: true,
  );

  static const Unit deltaCelsius = Unit(
    symbol: 'Δ°C',
    dimension: Dimension.temperature,
    factor: 1,
    isDelta: true,
  );

  static const Unit deltaFahrenheit = Unit(
    symbol: 'Δ°F',
    dimension: Dimension.temperature,
    factor: 5 / 9,
    isDelta: true,
  );

  @override
  String toString() => symbol;
}
