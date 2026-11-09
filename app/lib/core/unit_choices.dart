import 'package:chemcal_engine/chemcal_engine.dart';

/// Units offered in pickers, in the order engineers reach for them. Only
/// those matching a variable's dimension are shown.
const List<String> commonUnits = [
  // length, area, volume
  'mm', 'cm', 'm', 'km', 'in', 'ft', 'm2', 'cm2', 'm3', 'L', 'mL', 'gal',
  // mass, amount
  'mg', 'g', 'kg', 't', 'lb', 'mmol', 'mol', 'kmol',
  // time
  's', 'min', 'h', 'd',
  // pressure
  'Pa', 'kPa', 'MPa', 'bar', 'mbar', 'atm', 'psi', 'mmHg',
  // energy, power
  'J', 'kJ', 'MJ', 'cal', 'kcal', 'Btu', 'W', 'kW', 'MW',
  // flow, velocity
  'm3/s', 'm3/h', 'L/min', 'L/s', 'kg/s', 'kg/h', 'm/s', 'km/h', 'ft/s',
  // density, concentration, molar
  'kg/m3', 'g/cm3', 'g/L', 'mol/L', 'mol/m3', 'kg/mol', 'g/mol',
  'J/mol', 'kJ/mol', 'J/(mol*K)',
  // viscosity
  'Pa*s', 'mPa*s', 'cP',
  // thermal
  'J/(kg*K)', 'kJ/(kg*K)', 'W/(m*K)', 'W/(m2*K)',
  // temperature
  'K', '°C', '°F', 'ΔK', 'Δ°C', 'Δ°F',
  // force
  'N', 'kN',
];

const Set<String> _angles = {'deg', 'rad', '°'};

/// Units a variable declared in [declared] may be entered in.
///
/// An absolute temperature never offers a difference unit, and a
/// difference never offers °C or °F: entering a 10-degree rise as "10 °C"
/// would silently become 283.15 K.
List<String> unitChoicesFor(String declared, UnitRegistry registry) {
  final base = registry.parse(declared);
  if (base.dimension.isDimensionless) {
    return _angles.contains(declared)
        ? [
            declared,
            ...{'deg', 'rad'}.difference({declared}),
          ]
        : [declared];
  }
  bool fits(Unit u) =>
      u.dimension == base.dimension &&
      (base.isDelta ? !u.isAffine : !u.isDelta);

  final out = <String>[declared];
  void add(String symbol) {
    if (out.contains(symbol)) return;
    try {
      if (fits(registry.parse(symbol))) out.add(symbol);
    } on ChemCalError {
      // A common unit the registry does not know is simply not offered.
    }
  }

  commonUnits.forEach(add);
  for (final unit in registry.unitsFor(base.dimension)) {
    add(unit.symbol);
  }
  return out;
}
