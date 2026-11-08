import 'package:meta/meta.dart';

import 'errors.dart';

/// An SI dimension as a vector of seven base exponents.
///
/// Exponents are stored in **half-units**: the stored integer is twice the
/// exponent, so `kg` is `massHalf == 2` and `sqrt(m)` is `lengthHalf == 1`.
/// Half-units exist because square roots appear in orifice and weir
/// correlations. Powers that would produce a non-integral half-unit are
/// rejected unless the base is dimensionless, where the exponent is
/// unconstrained — which covers correlations such as `Re^0.8`.
///
/// Constructor parameters are also half-units: `Dimension(mass: 2)` is kg.
@immutable
class Dimension {
  const Dimension({
    int mass = 0,
    int length = 0,
    int time = 0,
    int amount = 0,
    int temperature = 0,
    int current = 0,
    int luminous = 0,
  })  : massHalf = mass,
        lengthHalf = length,
        timeHalf = time,
        amountHalf = amount,
        temperatureHalf = temperature,
        currentHalf = current,
        luminousHalf = luminous;

  final int massHalf;
  final int lengthHalf;
  final int timeHalf;
  final int amountHalf;
  final int temperatureHalf;
  final int currentHalf;
  final int luminousHalf;

  static const Dimension dimensionless = Dimension();
  static const Dimension mass = Dimension(mass: 2);
  static const Dimension length = Dimension(length: 2);
  static const Dimension time = Dimension(time: 2);
  static const Dimension amount = Dimension(amount: 2);
  static const Dimension temperature = Dimension(temperature: 2);
  static const Dimension current = Dimension(current: 2);
  static const Dimension luminous = Dimension(luminous: 2);

  List<int> get _halves => [
        massHalf,
        lengthHalf,
        timeHalf,
        amountHalf,
        temperatureHalf,
        currentHalf,
        luminousHalf,
      ];

  static Dimension _fromHalves(List<int> h) => Dimension(
        mass: h[0],
        length: h[1],
        time: h[2],
        amount: h[3],
        temperature: h[4],
        current: h[5],
        luminous: h[6],
      );

  Dimension operator *(Dimension other) {
    final a = _halves, b = other._halves;
    return _fromHalves([for (var i = 0; i < 7; i++) a[i] + b[i]]);
  }

  Dimension operator /(Dimension other) {
    final a = _halves, b = other._halves;
    return _fromHalves([for (var i = 0; i < 7; i++) a[i] - b[i]]);
  }

  /// Raises this dimension to [exponent].
  ///
  /// Throws [DimensionError] when the result would need a fractional
  /// half-unit, naming the exponent, unless this dimension is dimensionless.
  Dimension pow(num exponent) {
    if (isDimensionless) return dimensionless;
    const names = [
      'mass',
      'length',
      'time',
      'amount',
      'temperature',
      'current',
      'luminous',
    ];
    final halves = _halves;
    final out = <int>[];
    for (var i = 0; i < 7; i++) {
      final scaled = halves[i] * exponent;
      final rounded = scaled.round();
      if ((scaled - rounded).abs() > 1e-9) {
        throw DimensionError(
          'cannot raise $symbolic to the power $exponent: the ${names[i]} '
          'exponent would become ${scaled / 2}, which is not a multiple of '
          '0.5',
        );
      }
      out.add(rounded);
    }
    return _fromHalves(out);
  }

  bool get isDimensionless => _halves.every((h) => h == 0);

  /// Human-readable rendering, e.g. `kg·m^-3`.
  String get symbolic {
    if (isDimensionless) return '1';
    const names = ['kg', 'm', 's', 'mol', 'K', 'A', 'cd'];
    final halves = _halves;
    final parts = <String>[];
    for (var i = 0; i < names.length; i++) {
      final half = halves[i];
      if (half == 0) continue;
      if (half == 2) {
        parts.add(names[i]);
        continue;
      }
      final text = half.isEven ? '${half ~/ 2}' : '${half / 2}';
      parts.add('${names[i]}^$text');
    }
    return parts.join('·');
  }

  @override
  bool operator ==(Object other) =>
      other is Dimension &&
      massHalf == other.massHalf &&
      lengthHalf == other.lengthHalf &&
      timeHalf == other.timeHalf &&
      amountHalf == other.amountHalf &&
      temperatureHalf == other.temperatureHalf &&
      currentHalf == other.currentHalf &&
      luminousHalf == other.luminousHalf;

  @override
  int get hashCode => Object.hashAll(_halves);

  @override
  String toString() => 'Dimension($symbolic)';
}
