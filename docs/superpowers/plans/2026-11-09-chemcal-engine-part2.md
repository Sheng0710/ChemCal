# ChemCal Engine Implementation Plan — Part 2 (Units and Chemistry)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans. Continues `2026-11-09-chemcal-engine.md`; read Part 1's Global Constraints and Review Focus first — they apply to every task here.

**Spec:** `docs/superpowers/specs/2026-11-09-chemcal-design.md`

Covers Tasks 6–10: units with affine temperature, compound unit parsing,
the element table, the chemical formula parser, and molar mass.

---

## Task 6: Unit with affine conversion

**Files:**
- Create: `packages/chemcal_engine/lib/src/unit.dart`
- Modify: `packages/chemcal_engine/lib/chemcal_engine.dart`
- Test: `packages/chemcal_engine/test/unit_test.dart`

**Interfaces:**
- Consumes: `Dimension` (Task 2), `Quantity` (Task 4), `UnitError`, `DimensionError` (Task 1)
- Produces:
  - `class Unit` with `const Unit({required String symbol, required Dimension dimension, required double factor, double offset = 0, bool isDelta = false})`
  - `double toSi(double displayValue)` → `displayValue * factor + offset`
  - `double fromSi(double siValue)` → `(siValue - offset) / factor`
  - `bool get isAffine` → `offset != 0`
  - `Quantity toQuantity(double displayValue, {int? id, double displayUncertainty = 0})` — converts value **and** uncertainty into SI (uncertainty scales by `factor` only, never by `offset`)
  - `double uncertaintyToSi(double displayUncertainty)` → `displayUncertainty * factor.abs()`
  - `Unit operator *(Unit other)`, `Unit operator /(Unit other)`, `Unit pow(num exponent)` — all throw `UnitError` if either operand `isAffine`
  - `static const Unit kelvin, celsius, fahrenheit, deltaKelvin, deltaCelsius, deltaFahrenheit`
  - `static const Unit one` (dimensionless, factor 1)

**This task owns Review Focus item 1** (affine temperature used multiplicatively).

- [ ] **Step 1: Write the failing test**

`packages/chemcal_engine/test/unit_test.dart`:
```dart
import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

void main() {
  group('multiplicative units', () {
    test('convert a display value into SI', () {
      const km = Unit(
        symbol: 'km',
        dimension: Dimension.length,
        factor: 1000,
      );
      expect(km.toSi(2), closeTo(2000, 1e-12));
      expect(km.fromSi(2000), closeTo(2, 1e-12));
      expect(km.isAffine, isFalse);
    });

    test('scale uncertainty by the factor', () {
      const km = Unit(
        symbol: 'km',
        dimension: Dimension.length,
        factor: 1000,
      );
      expect(km.uncertaintyToSi(0.5), closeTo(500, 1e-12));
    });

    test('round-trip is lossless', () {
      const psi = Unit(
        symbol: 'psi',
        dimension: Dimension(mass: 2, length: -2, time: -4),
        factor: 6894.757293168361,
      );
      for (final v in [0.0, 1.0, 14.6959, 1e-6, 1e6]) {
        expect(psi.fromSi(psi.toSi(v)), closeTo(v, v.abs() * 1e-12 + 1e-15));
      }
    });
  });

  group('affine temperature', () {
    test('celsius converts by offset, not just factor', () {
      expect(Unit.celsius.toSi(25), closeTo(298.15, 1e-12));
      expect(Unit.celsius.toSi(0), closeTo(273.15, 1e-12));
      expect(Unit.celsius.fromSi(373.15), closeTo(100, 1e-12));
      expect(Unit.celsius.isAffine, isTrue);
    });

    test('fahrenheit converts correctly at both reference points', () {
      expect(Unit.fahrenheit.toSi(32), closeTo(273.15, 1e-10));
      expect(Unit.fahrenheit.toSi(212), closeTo(373.15, 1e-10));
      expect(Unit.fahrenheit.fromSi(273.15), closeTo(32, 1e-10));
    });

    test('an uncertainty in celsius is NOT shifted by the offset', () {
      // A reading of 25 +/- 1 degC is 298.15 +/- 1 K. Applying the offset
      // to the uncertainty would give 274.15 K, which is nonsense. This is
      // the single most common bug in engineering calculators.
      expect(Unit.celsius.uncertaintyToSi(1), closeTo(1, 1e-12));
      expect(Unit.fahrenheit.uncertaintyToSi(1.8), closeTo(1, 1e-10));
    });

    test('toQuantity converts value and uncertainty consistently', () {
      final q = Unit.celsius.toQuantity(25, id: 1, displayUncertainty: 0.5);
      expect(q.value, closeTo(298.15, 1e-12));
      expect(q.standardUncertainty, closeTo(0.5, 1e-12));
      expect(q.dimension, Dimension.temperature);
    });
  });

  group('delta temperature units', () {
    test('a delta unit ignores the offset', () {
      expect(Unit.deltaCelsius.toSi(10), closeTo(10, 1e-12));
      expect(Unit.deltaFahrenheit.toSi(9), closeTo(5, 1e-10));
      expect(Unit.deltaCelsius.isAffine, isFalse);
    });

    test('a delta unit is marked as such', () {
      expect(Unit.deltaCelsius.isDelta, isTrue);
      expect(Unit.celsius.isDelta, isFalse);
    });
  });

  group('affine units cannot be combined', () {
    test('multiplying by an affine unit is rejected by name', () {
      expect(
        () => Unit.celsius * Unit.one,
        throwsA(
          isA<UnitError>()
              .having((e) => e.message, 'message', contains('°C')),
        ),
      );
    });

    test('dividing by an affine unit is rejected', () {
      // kJ/(kg*degC) is a common but ill-formed way to write a specific
      // heat capacity; the correct compound unit uses delta degC.
      expect(() => Unit.one / Unit.celsius, throwsA(isA<UnitError>()));
    });

    test('raising an affine unit to a power is rejected', () {
      expect(() => Unit.celsius.pow(2), throwsA(isA<UnitError>()));
    });

    test('delta temperature units CAN be combined', () {
      final specificHeat = Unit.one / Unit.deltaCelsius;
      expect(specificHeat.dimension, Dimension.temperature.pow(-1));
    });
  });

  test('compound units multiply factors and dimensions', () {
    const km = Unit(symbol: 'km', dimension: Dimension.length, factor: 1000);
    const hour = Unit(symbol: 'h', dimension: Dimension.time, factor: 3600);
    final kmPerHour = km / hour;
    expect(kmPerHour.factor, closeTo(1000 / 3600, 1e-15));
    expect(kmPerHour.dimension, Dimension.length / Dimension.time);
    expect(kmPerHour.toSi(36), closeTo(10, 1e-12));
  });
}
```

- [ ] **Step 2: Run it to make sure it fails**

Run: `cd packages/chemcal_engine && dart test test/unit_test.dart`
Expected: FAIL — `Undefined name 'Unit'`.

- [ ] **Step 3: Implement Unit**

`packages/chemcal_engine/lib/src/unit.dart`:
```dart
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
```

- [ ] **Step 4: Export it**

In `packages/chemcal_engine/lib/chemcal_engine.dart` add:
```dart
export 'src/unit.dart';
```

- [ ] **Step 5: Run the tests and make sure they pass**

Run: `cd packages/chemcal_engine && dart test test/unit_test.dart`
Expected: all tests PASS (14 at this point).

- [ ] **Step 6: Run the whole suite and the analyzer**

Run: `cd packages/chemcal_engine && dart test && dart analyze`
Expected: all PASS, `No issues found!`

- [ ] **Step 7: Commit**

```bash
git add -A
git commit -m "feat(engine): add Unit with affine temperature handling"
```

---

## Task 7: Unit registry and compound unit parsing

**Files:**
- Create: `packages/chemcal_engine/lib/src/unit_registry.dart`
- Create: `packages/chemcal_engine/lib/src/unit_expression.dart`
- Modify: `packages/chemcal_engine/lib/chemcal_engine.dart`
- Test: `packages/chemcal_engine/test/unit_registry_test.dart`
- Test: `packages/chemcal_engine/test/unit_expression_test.dart`

**Interfaces:**
- Consumes: `Unit` (Task 6), `Dimension`, `UnitError`
- Produces:
  - `class UnitRegistry` with `UnitRegistry.standard()`, `Unit? lookup(String symbol)`, `Unit parse(String expression)`, `List<Unit> unitsFor(Dimension dimension)`, `void register(Unit unit, {List<String> aliases})`
  - `Unit parseUnitExpression(String source, UnitRegistry registry)` in `unit_expression.dart`
  - Grammar: `Expr := Term (('*' | '·' | '/') Term)*`, `Term := Symbol ('^' Integer)? | Digits`, where a bare `3` in `m3` is also accepted as an exponent (so `kg/m3` parses as `kg/m^3`)

- [ ] **Step 1: Write the failing test for the expression parser**

`packages/chemcal_engine/test/unit_expression_test.dart`:
```dart
import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

void main() {
  final registry = UnitRegistry.standard();

  Unit parse(String s) => parseUnitExpression(s, registry);

  test('parses a bare symbol', () {
    expect(parse('kg').dimension, Dimension.mass);
    expect(parse('kg').factor, closeTo(1, 1e-15));
  });

  test('parses an SI prefix', () {
    expect(parse('km').factor, closeTo(1000, 1e-12));
    expect(parse('mm').factor, closeTo(1e-3, 1e-18));
    expect(parse('MPa').factor, closeTo(1e6, 1e-6));
    expect(parse('kJ').factor, closeTo(1000, 1e-9));
  });

  test('parses a trailing digit as an exponent, as engineers write it', () {
    final density = parse('kg/m3');
    expect(density.dimension, Dimension.mass / Dimension.length.pow(3));
    expect(density.toSi(1000), closeTo(1000, 1e-9));
  });

  test('parses an explicit caret exponent', () {
    expect(parse('m^3').dimension, Dimension.length.pow(3));
    expect(parse('s^-1').dimension, Dimension.time.pow(-1));
  });

  test('parses a product with either separator', () {
    expect(parse('Pa*s').dimension, parse('Pa·s').dimension);
  });

  test('parses a parenthesised denominator', () {
    // specific heat capacity
    final cp = parse('kJ/(kg*K)');
    expect(
      cp.dimension,
      Dimension.length.pow(2) / Dimension.time.pow(2) / Dimension.temperature,
    );
    expect(cp.toSi(4.18), closeTo(4180, 1e-6));
  });

  test('treats successive divisions left-associatively', () {
    // W/m/K must equal W/(m*K)
    expect(parse('W/m/K').dimension, parse('W/(m*K)').dimension);
    expect(parse('W/m/K').factor, closeTo(parse('W/(m*K)').factor, 1e-15));
  });

  test('parses dimensionless 1', () {
    expect(parse('1').dimension.isDimensionless, isTrue);
    expect(parse('-').dimension.isDimensionless, isTrue);
  });

  test('names an unknown unit in the error', () {
    expect(
      () => parse('kg/flurbs'),
      throwsA(
        isA<UnitError>()
            .having((e) => e.message, 'message', contains('flurbs')),
      ),
    );
  });

  test('reports an unbalanced parenthesis', () {
    expect(() => parse('kJ/(kg*K'), throwsA(isA<UnitError>()));
  });

  test('rejects an affine unit inside a compound expression', () {
    // kJ/(kg*degC) is ill-formed; the delta form is the correct one.
    expect(() => parse('kJ/(kg*°C)'), throwsA(isA<UnitError>()));
    expect(parse('kJ/(kg*Δ°C)').dimension, parse('kJ/(kg*K)').dimension);
  });

  test('an affine unit alone is fine', () {
    expect(parse('°C').isAffine, isTrue);
  });
}
```

- [ ] **Step 2: Write the failing test for the registry**

`packages/chemcal_engine/test/unit_registry_test.dart`:
```dart
import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

void main() {
  final registry = UnitRegistry.standard();

  test('knows the SI base units', () {
    for (final symbol in ['kg', 'm', 's', 'mol', 'K', 'A', 'cd']) {
      final unit = registry.lookup(symbol);
      expect(unit, isNotNull, reason: 'missing $symbol');
      expect(unit!.factor, closeTo(1, 1e-15));
    }
  });

  test('knows the derived units engineers actually type', () {
    const expected = {
      'N': Dimension(mass: 2, length: 2, time: -4),
      'Pa': Dimension(mass: 2, length: -2, time: -4),
      'J': Dimension(mass: 2, length: 4, time: -4),
      'W': Dimension(mass: 2, length: 4, time: -6),
      'L': Dimension(length: 6),
      'bar': Dimension(mass: 2, length: -2, time: -4),
      'atm': Dimension(mass: 2, length: -2, time: -4),
      'psi': Dimension(mass: 2, length: -2, time: -4),
      'min': Dimension(time: 2),
      'h': Dimension(time: 2),
      'g': Dimension(mass: 2),
      't': Dimension(mass: 2),
      'cP': Dimension(mass: 2, length: -2, time: -2),
      'poise': Dimension(mass: 2, length: -2, time: -2),
    };
    expected.forEach((symbol, dimension) {
      final unit = registry.lookup(symbol);
      expect(unit, isNotNull, reason: 'missing $symbol');
      expect(unit!.dimension, dimension, reason: 'wrong dimension for $symbol');
    });
  });

  test('conversion factors are right for the pressure units', () {
    expect(registry.lookup('bar')!.toSi(1), closeTo(1e5, 1e-9));
    expect(registry.lookup('atm')!.toSi(1), closeTo(101325, 1e-9));
    expect(registry.lookup('psi')!.toSi(1), closeTo(6894.757293168361, 1e-6));
    expect(registry.lookup('kPa')!.toSi(1), closeTo(1000, 1e-9));
  });

  test('conversion factors are right for the volume and flow units', () {
    expect(registry.lookup('L')!.toSi(1), closeTo(1e-3, 1e-18));
    expect(registry.lookup('mL')!.toSi(1), closeTo(1e-6, 1e-21));
    expect(registry.parse('m3/h').toSi(3600), closeTo(1, 1e-12));
  });

  test('viscosity units convert correctly', () {
    // 1 cP = 1 mPa.s = 1e-3 Pa.s
    expect(registry.lookup('cP')!.toSi(1), closeTo(1e-3, 1e-18));
    expect(registry.lookup('poise')!.toSi(1), closeTo(0.1, 1e-15));
  });

  test('degrees convert to radians', () {
    expect(registry.lookup('deg')!.toSi(180), closeTo(3.141592653589793, 1e-12));
  });

  test('unitsFor offers every unit of a dimension, for a UI dropdown', () {
    final pressures = registry.unitsFor(
      const Dimension(mass: 2, length: -2, time: -4),
    );
    expect(pressures.map((u) => u.symbol), containsAll(['Pa', 'bar', 'psi']));
  });

  test('registering a unit makes it and its aliases findable', () {
    final r = UnitRegistry.standard()
      ..register(
        const Unit(symbol: 'bbl', dimension: Dimension(length: 6), factor: 0.158987294928),
        aliases: ['barrel'],
      );
    expect(r.lookup('bbl')!.factor, closeTo(0.158987294928, 1e-15));
    expect(r.lookup('barrel')!.symbol, 'bbl');
  });

  test('lookup returns null rather than throwing for an unknown symbol', () {
    expect(registry.lookup('flurbs'), isNull);
  });
}
```

- [ ] **Step 3: Run both to make sure they fail**

Run: `cd packages/chemcal_engine && dart test test/unit_registry_test.dart test/unit_expression_test.dart`
Expected: FAIL — `Undefined name 'UnitRegistry'`.

- [ ] **Step 4: Implement the registry**

`packages/chemcal_engine/lib/src/unit_registry.dart`. Build the table from
SI base units, then derived units, then the non-SI units engineers type.
Prefixes are applied by the expression parser, not stored.

```dart
import 'dimension.dart';
import 'unit.dart';
import 'unit_expression.dart';

/// Catalogue of units the engine understands, keyed by symbol and alias.
///
/// Prefixes are not stored. `parseUnitExpression` strips a prefix and
/// multiplies the factor, so `kPa` resolves from `Pa` without the table
/// carrying every prefix combination.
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
      ..register(const Unit(symbol: 'm', dimension: Dimension.length, factor: 1))
      ..register(const Unit(symbol: 's', dimension: Dimension.time, factor: 1))
      ..register(const Unit(symbol: 'mol', dimension: Dimension.amount, factor: 1))
      ..register(Unit.kelvin)
      ..register(const Unit(symbol: 'A', dimension: Dimension.current, factor: 1))
      ..register(const Unit(symbol: 'cd', dimension: Dimension.luminous, factor: 1))
      // dimensionless
      ..register(Unit.one, aliases: ['-', 'rad', 'dimensionless'])
      ..register(const Unit(
        symbol: 'deg',
        dimension: Dimension.dimensionless,
        factor: 3.141592653589793 / 180,
      ), aliases: ['°'])
      // mass: the SI base unit is the kilogram, so the gram is a
      // 1e-3 factor rather than the prefix root
      ..register(const Unit(symbol: 'g', dimension: Dimension.mass, factor: 1e-3))
      ..register(const Unit(symbol: 't', dimension: Dimension.mass, factor: 1000),
          aliases: ['tonne'])
      // derived
      ..register(const Unit(symbol: 'N', dimension: force, factor: 1))
      ..register(const Unit(symbol: 'Pa', dimension: pressure, factor: 1))
      ..register(const Unit(symbol: 'J', dimension: energy, factor: 1))
      ..register(const Unit(symbol: 'W', dimension: power, factor: 1))
      ..register(const Unit(symbol: 'Hz', dimension: Dimension(time: -2), factor: 1))
      // non-SI in common engineering use
      ..register(const Unit(symbol: 'bar', dimension: pressure, factor: 1e5))
      ..register(const Unit(symbol: 'atm', dimension: pressure, factor: 101325))
      ..register(const Unit(symbol: 'psi', dimension: pressure, factor: 6894.757293168361))
      ..register(const Unit(symbol: 'mmHg', dimension: pressure, factor: 133.322387415),
          aliases: ['torr'])
      ..register(const Unit(symbol: 'L', dimension: volume, factor: 1e-3),
          aliases: ['l', 'litre', 'liter'])
      ..register(const Unit(symbol: 'min', dimension: Dimension.time, factor: 60))
      ..register(const Unit(symbol: 'h', dimension: Dimension.time, factor: 3600),
          aliases: ['hr'])
      ..register(const Unit(symbol: 'd', dimension: Dimension.time, factor: 86400),
          aliases: ['day'])
      ..register(const Unit(symbol: 'cal', dimension: energy, factor: 4.184))
      ..register(const Unit(symbol: 'Btu', dimension: energy, factor: 1055.05585262))
      ..register(const Unit(symbol: 'poise', dimension: viscosity, factor: 0.1),
          aliases: ['P'])
      ..register(const Unit(symbol: 'cP', dimension: viscosity, factor: 1e-3),
          aliases: ['centipoise'])
      ..register(const Unit(symbol: 'St', dimension: Dimension(length: 4, time: -2), factor: 1e-4),
          aliases: ['stokes'])
      ..register(const Unit(symbol: 'in', dimension: Dimension.length, factor: 0.0254),
          aliases: ['inch'])
      ..register(const Unit(symbol: 'ft', dimension: Dimension.length, factor: 0.3048),
          aliases: ['foot'])
      ..register(const Unit(symbol: 'lb', dimension: Dimension.mass, factor: 0.45359237),
          aliases: ['lbm'])
      ..register(const Unit(symbol: 'gal', dimension: volume, factor: 0.003785411784),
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

  Unit? lookup(String symbol) => _bySymbol[symbol];

  /// Every registered unit of the given [dimension], for a UI dropdown.
  /// Affine units are included; delta units appear only for temperature.
  List<Unit> unitsFor(Dimension dimension) =>
      _all.where((u) => u.dimension == dimension).toList(growable: false);

  Unit parse(String expression) => parseUnitExpression(expression, this);
}
```

- [ ] **Step 5: Implement the expression parser**

`packages/chemcal_engine/lib/src/unit_expression.dart`:
```dart
import 'errors.dart';
import 'unit.dart';
import 'unit_registry.dart';

/// SI prefixes, longest symbol first so that `da` is tried before `d`.
const Map<String, double> _prefixes = {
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

/// Parses a compound unit expression such as `kg/m3`, `Pa*s` or
/// `kJ/(kg*K)` into a single [Unit].
///
/// Division is left-associative, so `W/m/K` equals `W/(m*K)` — which is
/// how engineers write thermal conductivity and what they mean by it.
Unit parseUnitExpression(String source, UnitRegistry registry) {
  final parser = _UnitParser(source, registry);
  final unit = parser._parseExpression();
  parser._skipSpace();
  if (!parser._atEnd) {
    throw UnitError(
      'unexpected "${parser._peek()}" at position ${parser._pos} in "$source"',
    );
  }
  return unit;
}

class _UnitParser {
  _UnitParser(this._source, this._registry);

  final String _source;
  final UnitRegistry _registry;
  int _pos = 0;

  bool get _atEnd => _pos >= _source.length;
  String _peek() => _source[_pos];

  void _skipSpace() {
    while (!_atEnd && _source[_pos] == ' ') {
      _pos++;
    }
  }

  Unit _parseExpression() {
    var unit = _parseTerm();
    while (true) {
      _skipSpace();
      if (_atEnd) break;
      final c = _peek();
      if (c == '*' || c == '·' || c == '.') {
        _pos++;
        unit = unit * _parseTerm();
      } else if (c == '/') {
        _pos++;
        unit = unit / _parseTerm();
      } else {
        break;
      }
    }
    return unit;
  }

  Unit _parseTerm() {
    _skipSpace();
    if (_atEnd) {
      throw UnitError('unexpected end of unit expression in "$_source"');
    }
    if (_peek() == '(') {
      _pos++;
      final inner = _parseExpression();
      _skipSpace();
      if (_atEnd || _peek() != ')') {
        throw UnitError('missing ")" in unit expression "$_source"');
      }
      _pos++;
      return _applyExponent(inner);
    }
    if (_peek() == '1' && (_pos + 1 >= _source.length || !_isDigit(_source[_pos + 1]))) {
      _pos++;
      return Unit.one;
    }
    final symbol = _readSymbol();
    final unit = _resolve(symbol);
    return _applyExponent(unit);
  }

  Unit _applyExponent(Unit unit) {
    _skipSpace();
    if (_atEnd) return unit;
    if (_peek() == '^') {
      _pos++;
      return unit.pow(_readExponent());
    }
    // A trailing digit is an exponent: `m3` means `m^3`, which is how
    // engineers type cubic metres.
    if (_isDigit(_peek())) {
      return unit.pow(_readExponent());
    }
    return unit;
  }

  int _readExponent() {
    _skipSpace();
    final start = _pos;
    if (!_atEnd && (_peek() == '-' || _peek() == '+')) _pos++;
    final digitsStart = _pos;
    while (!_atEnd && _isDigit(_peek())) {
      _pos++;
    }
    if (_pos == digitsStart) {
      throw UnitError('missing exponent at position $start in "$_source"');
    }
    return int.parse(_source.substring(start, _pos));
  }

  String _readSymbol() {
    final start = _pos;
    while (!_atEnd && _isSymbolChar(_peek())) {
      _pos++;
    }
    if (_pos == start) {
      throw UnitError(
        'expected a unit symbol at position $start in "$_source"',
      );
    }
    return _source.substring(start, _pos);
  }

  /// Resolves a symbol directly, then with an SI prefix stripped.
  Unit _resolve(String symbol) {
    final direct = _registry.lookup(symbol);
    if (direct != null) return direct;

    for (final entry in _prefixes.entries) {
      final prefix = entry.key;
      if (symbol.length <= prefix.length || !symbol.startsWith(prefix)) {
        continue;
      }
      final base = _registry.lookup(symbol.substring(prefix.length));
      if (base == null) continue;
      if (base.isAffine) {
        throw UnitError('cannot prefix the affine unit ${base.symbol}');
      }
      return Unit(
        symbol: symbol,
        dimension: base.dimension,
        factor: base.factor * entry.value,
        isDelta: base.isDelta,
      );
    }
    throw UnitError('unknown unit "$symbol" in "$_source"');
  }

  static bool _isDigit(String c) {
    final code = c.codeUnitAt(0);
    return code >= 0x30 && code <= 0x39;
  }

  /// Everything that is not an operator, a bracket, a space or a digit is
  /// part of a symbol. This deliberately admits `°` and `Δ`, so `°C` and
  /// `Δ°C` lex as single symbols.
  static bool _isSymbolChar(String c) {
    if (c == '*' || c == '/' || c == '^' || c == '(' || c == ')' || c == ' ') {
      return false;
    }
    if (c == '·' || c == '.') return false;
    return !_isDigit(c);
  }
}
```

- [ ] **Step 6: Pin the prefix ordering with a test**

`_resolve` iterates `_prefixes` in insertion order and takes the first
match, so longer prefixes must be declared first — `da` before `d`, or
`dam` would resolve as deci-metre-ish nonsense. A Dart map literal
preserves insertion order and `da` is first, so this holds today, but a
future reordering would break it silently. Pin it.

Add to `unit_expression_test.dart`:
```dart
  test('longer prefixes win over shorter ones', () {
    expect(parse('dam').factor, closeTo(10, 1e-12));
    expect(parse('dm').factor, closeTo(0.1, 1e-12));
  });

  test('a prefix is never stripped when the whole symbol is known', () {
    // `min` must stay minutes, not milli-inches; `cd` must stay candela,
    // not centi-day; `t` must stay tonne.
    expect(parse('min').dimension, Dimension.time);
    expect(parse('min').factor, closeTo(60, 1e-12));
    expect(parse('cd').dimension, Dimension.luminous);
    expect(parse('t').factor, closeTo(1000, 1e-12));
  });
```

The second test matters: `_resolve` tries a direct lookup **before**
stripping any prefix, which is what keeps `min`, `cd`, `cal` and `t`
from being mangled. If that order is ever reversed, these fail.

- [ ] **Step 7: Export both**

In `packages/chemcal_engine/lib/chemcal_engine.dart` add:
```dart
export 'src/unit_expression.dart';
export 'src/unit_registry.dart';
```

- [ ] **Step 8: Run the tests and make sure they pass**

Run: `cd packages/chemcal_engine && dart test test/unit_registry_test.dart test/unit_expression_test.dart`
Expected: all tests PASS (27 at this point).

- [ ] **Step 9: Run the whole suite and the analyzer**

Run: `cd packages/chemcal_engine && dart test && dart analyze`
Expected: all PASS, `No issues found!`

- [ ] **Step 10: Commit**

```bash
git add -A
git commit -m "feat(engine): add unit registry and compound unit expression parser"
```

---

## Tasks 8 to 10

Continued in `2026-11-09-chemcal-engine-part3.md`: the element table,
the chemical formula parser, and molar mass with correct per-element
aggregation.
