import 'dimension.dart';
import 'unit.dart';
import 'unit_expression.dart';

/// Catalogue of units the engine understands, keyed by symbol and alias.
///
/// Prefixes are not stored. `parseUnitExpression` strips a prefix and
/// multiplies the factor, so `kPa` resolves from `Pa` without the table
/// carrying every prefix combination.
/// SI prefixes, longest symbol first so that `da` is tried before `d`.
const Map<String, double> siPrefixes = {
  'da': 1e1,
  'h': 1e2,
  'k': 1e3,
  'M': 1e6,
  'G': 1e9,
  'T': 1e12,
  'P': 1e15,
  'd': 1e-1,
  'c': 1e-2,
  'm': 1e-3,
  'u': 1e-6,
  'µ': 1e-6,
  'n': 1e-9,
  'p': 1e-12,
};

class UnitRegistry {
  UnitRegistry._();

  factory UnitRegistry.standard() {
    final r = UnitRegistry._();

    const pressure = Dimension(mass: 2, length: -2, time: -4);
    const energy = Dimension(mass: 2, length: 4, time: -4);
    const power = Dimension(mass: 2, length: 4, time: -6);
    const force = Dimension(mass: 2, length: 2, time: -4);
    const viscosity = Dimension(mass: 2, length: -2, time: -2);
    const volume = Dimension(length: 6);

    // SI base
    r
      ..register(const Unit(symbol: 'kg', dimension: Dimension.mass, factor: 1))
      ..register(
          const Unit(symbol: 'm', dimension: Dimension.length, factor: 1))
      ..register(const Unit(symbol: 's', dimension: Dimension.time, factor: 1))
      ..register(
          const Unit(symbol: 'mol', dimension: Dimension.amount, factor: 1))
      ..register(Unit.kelvin)
      ..register(
          const Unit(symbol: 'A', dimension: Dimension.current, factor: 1))
      ..register(
          const Unit(symbol: 'cd', dimension: Dimension.luminous, factor: 1))
      // dimensionless
      ..register(Unit.one, aliases: ['-', 'rad', 'dimensionless'])
      ..register(
          const Unit(
            symbol: 'deg',
            dimension: Dimension.dimensionless,
            factor: 3.141592653589793 / 180,
          ),
          aliases: ['°'])
      // mass: the SI base unit is the kilogram, so the gram is a
      // 1e-3 factor rather than the prefix root
      ..register(
          const Unit(symbol: 'g', dimension: Dimension.mass, factor: 1e-3))
      ..register(
          const Unit(symbol: 't', dimension: Dimension.mass, factor: 1000),
          aliases: ['tonne'])
      // derived
      ..register(const Unit(symbol: 'N', dimension: force, factor: 1))
      ..register(const Unit(symbol: 'Pa', dimension: pressure, factor: 1))
      ..register(const Unit(symbol: 'J', dimension: energy, factor: 1))
      ..register(const Unit(symbol: 'W', dimension: power, factor: 1))
      ..register(
          const Unit(symbol: 'Hz', dimension: Dimension(time: -2), factor: 1))
      // non-SI in common engineering use
      ..register(const Unit(symbol: 'bar', dimension: pressure, factor: 1e5))
      ..register(const Unit(symbol: 'atm', dimension: pressure, factor: 101325))
      ..register(const Unit(
          symbol: 'psi', dimension: pressure, factor: 6894.757293168361))
      // Conventional millimetre of mercury (13.5951 g/cm3 mercury under
      // standard gravity). Not the same unit as the torr.
      ..register(const Unit(
          symbol: 'mmHg', dimension: pressure, factor: 133.322387415))
      // 1 Torr is exactly 1/760 of a standard atmosphere.
      ..register(
          const Unit(symbol: 'Torr', dimension: pressure, factor: 101325 / 760),
          aliases: ['torr'])
      ..register(const Unit(symbol: 'L', dimension: volume, factor: 1e-3),
          aliases: ['l', 'litre', 'liter'])
      ..register(
          const Unit(symbol: 'min', dimension: Dimension.time, factor: 60))
      ..register(
          const Unit(symbol: 'h', dimension: Dimension.time, factor: 3600),
          aliases: ['hr'])
      ..register(
          const Unit(symbol: 'd', dimension: Dimension.time, factor: 86400),
          aliases: ['day'])
      ..register(const Unit(symbol: 'cal', dimension: energy, factor: 4.184))
      ..register(
          const Unit(symbol: 'Btu', dimension: energy, factor: 1055.05585262))
      ..register(const Unit(symbol: 'poise', dimension: viscosity, factor: 0.1),
          aliases: ['P'])
      ..register(const Unit(symbol: 'cP', dimension: viscosity, factor: 1e-3),
          aliases: ['centipoise'])
      ..register(
          const Unit(
              symbol: 'St',
              dimension: Dimension(length: 4, time: -2),
              factor: 1e-4),
          aliases: ['stokes'])
      ..register(
          const Unit(symbol: 'in', dimension: Dimension.length, factor: 0.0254),
          aliases: ['inch'])
      ..register(
          const Unit(symbol: 'ft', dimension: Dimension.length, factor: 0.3048),
          aliases: ['foot'])
      ..register(
          const Unit(
              symbol: 'lb', dimension: Dimension.mass, factor: 0.45359237),
          aliases: ['lbm'])
      ..register(
          const Unit(symbol: 'gal', dimension: volume, factor: 0.003785411784),
          aliases: ['USgal'])
      // temperature, absolute and difference
      ..register(Unit.celsius, aliases: ['degC', 'C'])
      ..register(Unit.fahrenheit, aliases: ['degF', 'F'])
      ..register(Unit.deltaKelvin, aliases: ['deltaK'])
      ..register(Unit.deltaCelsius, aliases: ['deltadegC', 'ΔC'])
      ..register(Unit.deltaFahrenheit, aliases: ['deltadegF', 'ΔF']);

    return r;
  }

  final Map<String, Unit> _bySymbol = {};
  final List<Unit> _all = [];

  void register(Unit unit, {List<String> aliases = const []}) {
    _bySymbol[unit.symbol] = unit;
    for (final alias in aliases) {
      _bySymbol[alias] = unit;
    }
    _all.add(unit);
  }

  /// Resolves [symbol] directly, then with an SI prefix stripped, so
  /// `kPa` and `mL` resolve from `Pa` and `L`. A direct match always wins,
  /// which keeps `min`, `cd` and `t` from being read as prefixed units.
  /// Affine units such as degrees Celsius never take a prefix. Returns null
  /// when nothing matches.
  Unit? lookup(String symbol) {
    final direct = _bySymbol[symbol];
    if (direct != null) return direct;
    for (final entry in siPrefixes.entries) {
      final prefix = entry.key;
      if (symbol.length <= prefix.length || !symbol.startsWith(prefix)) {
        continue;
      }
      final base = _bySymbol[symbol.substring(prefix.length)];
      if (base == null || base.isAffine) continue;
      return Unit(
        symbol: symbol,
        dimension: base.dimension,
        factor: base.factor * entry.value,
        isDelta: base.isDelta,
      );
    }
    return null;
  }

  /// Every registered unit of the given [dimension], for a UI dropdown.
  /// Affine units are included; delta units appear only for temperature.
  List<Unit> unitsFor(Dimension dimension) =>
      _all.where((u) => u.dimension == dimension).toList(growable: false);

  Unit parse(String expression) => parseUnitExpression(expression, this);
}
