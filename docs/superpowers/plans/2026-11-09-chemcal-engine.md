# ChemCal Engine Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build `chemcal_engine`, a pure-Dart library that evaluates chemical and engineering formulas with dimensional checking and uncertainty propagation.

**Architecture:** One immutable `Quantity` type carries a value in SI base units, a `Dimension` exponent vector, and a `Gradient` of uncertainty terms. All arithmetic flows through it, so unit checking and uncertainty propagation happen as side effects of ordinary evaluation. A Pratt parser produces an AST that the evaluator walks with `Quantity` semantics; a Brent solver inverts formulas that cannot be isolated symbolically.

**Tech Stack:** Dart 3 (no Flutter dependency), `package:test`, `package:meta`.

**Spec:** `docs/superpowers/specs/2026-11-09-chemcal-design.md`

## Global Constraints

- Package `chemcal_engine` has **zero Flutter dependencies** — `dart test` must run it with no emulator.
- All values stored internally in **SI base units**; display units convert only at the edges.
- Arithmetic is **IEEE-754 double**, never decimal (see spec §4.1).
- Dimension exponents stored as **integers in half-units** (stored value = 2 × exponent).
- Uncertainty uses **GUM first-order propagation via forward-mode AD**; inputs assumed independent.
- Element data is **IUPAC/CIAAW 2021**, cited in-source with revision date.
- Constants are **CODATA 2022**; SI-exact constants carry zero uncertainty.
- Dart SDK constraint `>=3.5.0 <4.0.0`.
- Every error thrown by the engine is a subclass of `ChemCalError` and carries a human-readable `message` naming the offending symbol or term.

## Review Focus

Input classes the spec implies but no feature task would naturally exercise. Each has its test assigned to the task that owns the code.

1. **Affine temperature used multiplicatively** — a user puts `25 °C` into `P*V = n*R*T`; the engine must use 298.15 K, not 25, and must reject `°C` where a temperature *difference* is required. (Task 6)
2. **Solver with no root in bracket or a flat function** — must raise a named error, never return a garbage root. (Task 14)
3. **Malformed or unknown chemical formula** — `Xx`, `H2O)`, `(`, empty string, `2H2O`, `C0`. Must name the symbol and position. (Task 9)
4. **Domain errors in maths functions** — `ln(0)`, `ln(-1)`, `sqrt(-1)`, `0^-1`, division by zero. Must raise, not silently yield NaN/Infinity into a result a user would trust. (Tasks 5, 4)
5. **Hostile or runaway expression** — deeply nested parentheses, thousands of nodes, `1e308*1e308` overflow. Must be capped and reported. (Tasks 11, 4)

---

## Task 1: Workspace scaffold

**Files:**
- Create: `pubspec.yaml`, `packages/chemcal_engine/pubspec.yaml`, `packages/chemcal_engine/lib/chemcal_engine.dart`, `packages/chemcal_engine/lib/src/errors.dart`, `packages/chemcal_engine/analysis_options.yaml`, `.gitignore`
- Test: `packages/chemcal_engine/test/errors_test.dart`

**Interfaces:**
- Consumes: nothing
- Produces: `ChemCalError` (abstract, `String get message`), `DimensionError`, `UnitError`, `FormulaSyntaxError`, `UnknownElementError`, `EvaluationError`, `SolverError`, `LimitExceededError` — all with `const` constructors taking a `message`, all overriding `toString()` as `'<RuntimeType>: <message>'`.

- [ ] **Step 1: Create the engine package manifest**

`packages/chemcal_engine/pubspec.yaml`:
```yaml
name: chemcal_engine
description: Dimensional and uncertainty-aware evaluation engine for ChemCal.
version: 0.1.0
publish_to: none

environment:
  sdk: ">=3.5.0 <4.0.0"

dependencies:
  meta: ^1.15.0

dev_dependencies:
  test: ^1.25.0
  lints: ^4.0.0
```

- [ ] **Step 2: Create analysis options**

`packages/chemcal_engine/analysis_options.yaml`:
```yaml
include: package:lints/recommended.yaml

analyzer:
  language:
    strict-casts: true
    strict-raw-types: true
  errors:
    missing_return: error
```

- [ ] **Step 3: Write the failing test**

`packages/chemcal_engine/test/errors_test.dart`:
```dart
import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

void main() {
  test('every engine error is a ChemCalError carrying its message', () {
    const errors = <ChemCalError>[
      DimensionError('cannot add kg to m'),
      UnitError('unknown unit "flurbs"'),
      FormulaSyntaxError('unexpected ")" at position 4'),
      UnknownElementError('unknown element "Xx" at position 0'),
      EvaluationError('ln of non-positive value'),
      SolverError('no sign change in bracket'),
      LimitExceededError('expression exceeds 2000 nodes'),
    ];
    for (final e in errors) {
      expect(e, isA<ChemCalError>());
      expect(e.message, isNotEmpty);
      expect(e.toString(), contains(e.message));
    }
  });

  test('toString names the error type', () {
    expect(
      const DimensionError('cannot add kg to m').toString(),
      'DimensionError: cannot add kg to m',
    );
  });
}
```

- [ ] **Step 4: Run it to make sure it fails**

Run: `cd packages/chemcal_engine && dart pub get && dart test test/errors_test.dart`
Expected: FAIL — `Error: Couldn't resolve the package 'chemcal_engine'` or undefined classes.

- [ ] **Step 5: Implement the errors**

`packages/chemcal_engine/lib/src/errors.dart`:
```dart
/// Base class for every error the engine raises.
///
/// Every message names the offending symbol, unit or term so the UI can
/// show it to the user without reformatting.
abstract class ChemCalError implements Exception {
  const ChemCalError(this.message);

  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// Dimensionally invalid operation, e.g. adding a mass to a length.
class DimensionError extends ChemCalError {
  const DimensionError(super.message);
}

/// Unknown or unparseable unit symbol.
class UnitError extends ChemCalError {
  const UnitError(super.message);
}

/// Malformed chemical or mathematical expression text.
class FormulaSyntaxError extends ChemCalError {
  const FormulaSyntaxError(super.message);
}

/// Element symbol not present in the element table.
class UnknownElementError extends ChemCalError {
  const UnknownElementError(super.message);
}

/// Runtime failure while evaluating a well-formed expression,
/// e.g. a domain error or division by zero.
class EvaluationError extends ChemCalError {
  const EvaluationError(super.message);
}

/// The numeric solver could not produce a trustworthy root.
class SolverError extends ChemCalError {
  const SolverError(super.message);
}

/// A structural or iteration guard was exceeded.
class LimitExceededError extends ChemCalError {
  const LimitExceededError(super.message);
}
```

- [ ] **Step 6: Create the barrel export**

`packages/chemcal_engine/lib/chemcal_engine.dart`:
```dart
/// Dimensional and uncertainty-aware evaluation engine for ChemCal.
library;

export 'src/errors.dart';
```

- [ ] **Step 7: Create the workspace manifest**

`pubspec.yaml` at the repository root:
```yaml
name: chemcal_workspace
publish_to: none

environment:
  sdk: ">=3.5.0 <4.0.0"
```

- [ ] **Step 8: Create the gitignore**

`.gitignore` at the repository root — append to the existing file:
```
# Dart / Flutter
.dart_tool/
.packages
build/
*.iml
.idea/

# Android signing — never commit
android/key.properties
*.jks
*.keystore

# Remember plugin scratch
.remember/tmp/
.remember/logs/
```

- [ ] **Step 9: Run the tests and make sure they pass**

Run: `cd packages/chemcal_engine && dart test test/errors_test.dart`
Expected: PASS, 2 tests.

- [ ] **Step 10: Commit**

```bash
git add -A
git commit -m "feat(engine): scaffold chemcal_engine package with error hierarchy"
```

---

## Task 2: Dimension

**Files:**
- Create: `packages/chemcal_engine/lib/src/dimension.dart`
- Modify: `packages/chemcal_engine/lib/chemcal_engine.dart`
- Test: `packages/chemcal_engine/test/dimension_test.dart`

**Interfaces:**
- Consumes: `DimensionError` (Task 1)
- Produces:
  - `class Dimension` with `const Dimension({int mass, length, time, amount, temperature, current, luminous})` — **all parameters are half-units (twice the exponent)**
  - `Dimension.dimensionless`, `Dimension.mass`, `Dimension.length`, `Dimension.time`, `Dimension.amount`, `Dimension.temperature`, `Dimension.current`, `Dimension.luminous` (static consts, each exponent 1 → stored 2)
  - `Dimension operator *(Dimension other)`, `Dimension operator /(Dimension other)`
  - `Dimension pow(num exponent)` — throws `DimensionError` if the result has non-integral half-units and the dimension is not dimensionless
  - `bool get isDimensionless`
  - `String get symbolic` — e.g. `'kg·m^-3'`, `'1'` for dimensionless
  - value equality and `hashCode`

- [ ] **Step 1: Write the failing test**

`packages/chemcal_engine/test/dimension_test.dart`:
```dart
import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

void main() {
  test('base dimensions store exponent 1 as 2 half-units', () {
    expect(Dimension.mass.mass, 2);
    expect(Dimension.mass.length, 0);
  });

  test('multiplication adds exponents', () {
    // force = mass * length / time^2
    final force = Dimension.mass * Dimension.length / Dimension.time.pow(2);
    expect(force.mass, 2);
    expect(force.length, 2);
    expect(force.time, -4);
  });

  test('division subtracts exponents', () {
    final density = Dimension.mass / Dimension.length.pow(3);
    expect(density.mass, 2);
    expect(density.length, -6);
  });

  test('dividing a dimension by itself is dimensionless', () {
    final ratio = Dimension.length / Dimension.length;
    expect(ratio.isDimensionless, isTrue);
    expect(ratio, Dimension.dimensionless);
  });

  test('half-integer powers are representable, for sqrt in correlations', () {
    final rootLength = Dimension.length.pow(0.5);
    expect(rootLength.length, 1); // one half-unit
    expect(rootLength * rootLength, Dimension.length);
  });

  test('non-representable power on a dimensional quantity is rejected', () {
    expect(
      () => Dimension.length.pow(0.8),
      throwsA(
        isA<DimensionError>().having(
          (e) => e.message,
          'message',
          contains('0.8'),
        ),
      ),
    );
  });

  test('any power of a dimensionless quantity is allowed', () {
    // Re^0.8 in Dittus-Boelter: the base is dimensionless, so the
    // exponent is unconstrained.
    expect(Dimension.dimensionless.pow(0.8), Dimension.dimensionless);
    expect(Dimension.dimensionless.pow(-1.37), Dimension.dimensionless);
  });

  test('equality is by value', () {
    expect(
      const Dimension(mass: 2, length: -6),
      const Dimension(mass: 2, length: -6),
    );
    expect(
      const Dimension(mass: 2, length: -6).hashCode,
      const Dimension(mass: 2, length: -6).hashCode,
    );
    expect(const Dimension(mass: 2), isNot(const Dimension(length: 2)));
  });

  test('symbolic rendering is readable', () {
    expect(Dimension.dimensionless.symbolic, '1');
    expect(Dimension.mass.symbolic, 'kg');
    expect((Dimension.mass / Dimension.length.pow(3)).symbolic, 'kg·m^-3');
    expect(Dimension.length.pow(0.5).symbolic, 'm^0.5');
  });
}
```

- [ ] **Step 2: Run it to make sure it fails**

Run: `cd packages/chemcal_engine && dart test test/dimension_test.dart`
Expected: FAIL — `Undefined name 'Dimension'`.

- [ ] **Step 3: Implement Dimension**

`packages/chemcal_engine/lib/src/dimension.dart`:
```dart
import 'package:meta/meta.dart';

import 'errors.dart';

/// An SI dimension as a vector of seven base exponents.
///
/// Exponents are stored in **half-units**: the stored integer is twice the
/// exponent, so `kg` is `mass: 2` and `sqrt(m)` is `length: 1`. Half-units
/// exist because square roots appear in orifice and weir correlations.
/// Powers that would produce a non-integral half-unit are rejected unless
/// the base is dimensionless, where the exponent is unconstrained — which
/// covers correlations such as `Re^0.8`.
@immutable
class Dimension {
  const Dimension({
    this.mass = 0,
    this.length = 0,
    this.time = 0,
    this.amount = 0,
    this.temperature = 0,
    this.current = 0,
    this.luminous = 0,
  });

  final int mass;
  final int length;
  final int time;
  final int amount;
  final int temperature;
  final int current;
  final int luminous;

  static const Dimension dimensionless = Dimension();
  static const Dimension mass_ = Dimension(mass: 2);
  static const Dimension length_ = Dimension(length: 2);
  static const Dimension time_ = Dimension(time: 2);
  static const Dimension amount_ = Dimension(amount: 2);
  static const Dimension temperature_ = Dimension(temperature: 2);
  static const Dimension current_ = Dimension(current: 2);
  static const Dimension luminous_ = Dimension(luminous: 2);

  Dimension operator *(Dimension other) => Dimension(
        mass: mass + other.mass,
        length: length + other.length,
        time: time + other.time,
        amount: amount + other.amount,
        temperature: temperature + other.temperature,
        current: current + other.current,
        luminous: luminous + other.luminous,
      );

  Dimension operator /(Dimension other) => Dimension(
        mass: mass - other.mass,
        length: length - other.length,
        time: time - other.time,
        amount: amount - other.amount,
        temperature: temperature - other.temperature,
        current: current - other.current,
        luminous: luminous - other.luminous,
      );

  /// Raises this dimension to [exponent].
  ///
  /// Throws [DimensionError] when the result would need a fractional
  /// half-unit, naming the exponent, unless this dimension is dimensionless.
  Dimension pow(num exponent) {
    if (isDimensionless) return dimensionless;
    int scale(int halfUnits, String name) {
      final scaled = halfUnits * exponent;
      final rounded = scaled.round();
      if ((scaled - rounded).abs() > 1e-9) {
        throw DimensionError(
          'cannot raise $symbolic to the power $exponent: the $name exponent '
          'would become ${scaled / 2}, which is not a multiple of 0.5',
        );
      }
      return rounded;
    }

    return Dimension(
      mass: scale(mass, 'mass'),
      length: scale(length, 'length'),
      time: scale(time, 'time'),
      amount: scale(amount, 'amount'),
      temperature: scale(temperature, 'temperature'),
      current: scale(current, 'current'),
      luminous: scale(luminous, 'luminous'),
    );
  }

  bool get isDimensionless =>
      mass == 0 &&
      length == 0 &&
      time == 0 &&
      amount == 0 &&
      temperature == 0 &&
      current == 0 &&
      luminous == 0;

  /// Human-readable rendering, e.g. `kg·m^-3`.
  String get symbolic {
    if (isDimensionless) return '1';
    const names = ['kg', 'm', 's', 'mol', 'K', 'A', 'cd'];
    final halves = [
      mass,
      length,
      time,
      amount,
      temperature,
      current,
      luminous,
    ];
    final parts = <String>[];
    for (var i = 0; i < names.length; i++) {
      final half = halves[i];
      if (half == 0) continue;
      if (half == 2) {
        parts.add(names[i]);
        continue;
      }
      final exponent = half / 2;
      final text = exponent == exponent.truncate()
          ? exponent.truncate().toString()
          : exponent.toString();
      parts.add('${names[i]}^$text');
    }
    return parts.join('·');
  }

  @override
  bool operator ==(Object other) =>
      other is Dimension &&
      mass == other.mass &&
      length == other.length &&
      time == other.time &&
      amount == other.amount &&
      temperature == other.temperature &&
      current == other.current &&
      luminous == other.luminous;

  @override
  int get hashCode => Object.hash(
        mass,
        length,
        time,
        amount,
        temperature,
        current,
        luminous,
      );

  @override
  String toString() => 'Dimension($symbolic)';
}
```

- [ ] **Step 4: Rename the static constants to match the test**

The test uses `Dimension.mass` for the static constant *and* `.mass` for the
instance field, which Dart forbids. Resolve it by renaming the **fields** to
avoid the clash: keep static names `Dimension.mass`, `Dimension.length`, …
and rename instance fields to `massHalf`, `lengthHalf`, `timeHalf`,
`amountHalf`, `temperatureHalf`, `currentHalf`, `luminousHalf`. Update
`dimension.dart` accordingly, and update the test to read `.massHalf` etc.
while continuing to construct with named parameters `mass:`, `length:`, …
(constructor parameter names may match static member names).

Final field/accessor contract — later tasks depend on exactly this:
```dart
// constructor: const Dimension({int mass, length, time, amount,
//                               temperature, current, luminous})
// fields:      massHalf, lengthHalf, timeHalf, amountHalf,
//              temperatureHalf, currentHalf, luminousHalf
// statics:     Dimension.dimensionless, .mass, .length, .time,
//              .amount, .temperature, .current, .luminous
```

- [ ] **Step 5: Export it**

In `packages/chemcal_engine/lib/chemcal_engine.dart` add:
```dart
export 'src/dimension.dart';
```

- [ ] **Step 6: Run the tests and make sure they pass**

Run: `cd packages/chemcal_engine && dart test test/dimension_test.dart`
Expected: PASS, 9 tests.

- [ ] **Step 7: Commit**

```bash
git add -A
git commit -m "feat(engine): add Dimension with half-unit exponents"
```

---

## Task 3: Gradient

**Files:**
- Create: `packages/chemcal_engine/lib/src/gradient.dart`
- Modify: `packages/chemcal_engine/lib/chemcal_engine.dart`
- Test: `packages/chemcal_engine/test/gradient_test.dart`

**Interfaces:**
- Consumes: nothing
- Produces:
  - `class Gradient` holding `Map<int, double> terms`, where `terms[i] == (dy/dx_i) * u(x_i)` — the partial derivative already weighted by that input's standard uncertainty
  - `Gradient.exact()` — empty, zero uncertainty
  - `Gradient.input(int id, double standardUncertainty)`
  - `Gradient.linear(double ca, Gradient a, double cb, Gradient b)` → `ca*a + cb*b`
  - `Gradient chain(double derivative)` → `derivative * this`
  - `double get standardUncertainty` → `sqrt(sum of squares)`
  - `bool get isExact`

**Why weighted terms rather than raw partials:** storing
`(dy/dx_i) * u(x_i)` makes a `Quantity` self-contained — it can report its
own uncertainty with no external registry of input sigmas. The solver
(Task 14) registers its unknown with `u = 1`, so that variable's term is
exactly `df/dx`, which is what the implicit function theorem needs.

- [ ] **Step 1: Write the failing test**

`packages/chemcal_engine/test/gradient_test.dart`:
```dart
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
    // z = x + y, u(x)=3, u(y)=4  ->  u(z) = 5
    final z = Gradient.linear(1, Gradient.input(1, 3), 1, Gradient.input(2, 4));
    expect(z.standardUncertainty, closeTo(5.0, 1e-12));
  });

  test('subtracting independent inputs also adds in quadrature', () {
    final z = Gradient.linear(1, Gradient.input(1, 3), -1, Gradient.input(2, 4));
    expect(z.standardUncertainty, closeTo(5.0, 1e-12));
  });

  test('the same input cancels itself exactly, not in quadrature', () {
    // z = x - x must be exactly zero uncertainty. Per-operation error
    // rules would wrongly report u*sqrt(2) here.
    final x = Gradient.input(1, 3);
    final z = Gradient.linear(1, x, -1, x);
    expect(z.standardUncertainty, closeTo(0.0, 1e-15));
  });

  test('the same input reinforces when added, not in quadrature', () {
    // z = x + x = 2x must give u(z) = 2*u(x) = 6, not 3*sqrt(2).
    final x = Gradient.input(1, 3);
    final z = Gradient.linear(1, x, 1, x);
    expect(z.standardUncertainty, closeTo(6.0, 1e-12));
    expect(z.standardUncertainty, isNot(closeTo(3 * math.sqrt2, 1e-6)));
  });

  test('chain rule scales every term', () {
    final g = Gradient.input(1, 0.2).chain(10);
    expect(g.standardUncertainty, closeTo(2.0, 1e-12));
  });

  test('chaining by zero makes the result exact', () {
    expect(Gradient.input(1, 0.2).chain(0).standardUncertainty, 0.0);
  });

  test('terms are not mutable from outside', () {
    final g = Gradient.input(1, 0.5);
    expect(() => g.terms[2] = 1.0, throwsUnsupportedError);
  });
}
```

- [ ] **Step 2: Run it to make sure it fails**

Run: `cd packages/chemcal_engine && dart test test/gradient_test.dart`
Expected: FAIL — `Undefined name 'Gradient'`.

- [ ] **Step 3: Implement Gradient**

`packages/chemcal_engine/lib/src/gradient.dart`:
```dart
import 'dart:collection';
import 'dart:math' as math;

import 'package:meta/meta.dart';

/// Forward-mode automatic differentiation state for uncertainty propagation.
///
/// Each entry maps an independent input's id to `(dy/dx_i) * u(x_i)` — the
/// partial derivative of this value with respect to that input, already
/// multiplied by the input's standard uncertainty. The combined standard
/// uncertainty is then the root sum of squares of the terms, which is the
/// GUM first-order expression:
///
///     u_c(y)^2 = SUM_i (dy/dx_i)^2 * u(x_i)^2
///
/// Keeping the terms per input — rather than applying error rules per
/// operation — is what makes repeated variables correct. For `z = x + x`
/// the terms combine to `2*u(x)`; a per-operation rule would wrongly
/// report `u(x)*sqrt(2)`.
///
/// Inputs are assumed mutually independent. Correlated inputs are not
/// modelled.
@immutable
class Gradient {
  Gradient._(Map<int, double> terms)
      : terms = UnmodifiableMapView<int, double>(terms);

  /// A value with no uncertainty, such as an SI-exact constant.
  factory Gradient.exact() => _exact;

  /// An independent input with the given [standardUncertainty].
  factory Gradient.input(int id, double standardUncertainty) {
    if (standardUncertainty == 0) return _exact;
    return Gradient._({id: standardUncertainty});
  }

  /// `ca * a + cb * b`, the general linear combination behind every
  /// two-operand rule.
  factory Gradient.linear(double ca, Gradient a, double cb, Gradient b) {
    if (a.isExact && b.isExact) return _exact;
    final out = <int, double>{};
    if (ca != 0) {
      for (final entry in a.terms.entries) {
        out[entry.key] = entry.value * ca;
      }
    }
    if (cb != 0) {
      for (final entry in b.terms.entries) {
        out[entry.key] = (out[entry.key] ?? 0) + entry.value * cb;
      }
    }
    out.removeWhere((_, value) => value == 0);
    if (out.isEmpty) return _exact;
    return Gradient._(out);
  }

  static final Gradient _exact = Gradient._(const <int, double>{});

  final Map<int, double> terms;

  /// Applies the chain rule for a single-argument function whose
  /// derivative at this point is [derivative].
  Gradient chain(double derivative) {
    if (isExact || derivative == 0) return _exact;
    return Gradient._({
      for (final entry in terms.entries) entry.key: entry.value * derivative,
    });
  }

  bool get isExact => terms.isEmpty;

  /// Combined standard uncertainty, GUM first order.
  double get standardUncertainty {
    if (terms.isEmpty) return 0;
    var sum = 0.0;
    for (final term in terms.values) {
      sum += term * term;
    }
    return math.sqrt(sum);
  }

  @override
  String toString() => 'Gradient(u=$standardUncertainty, n=${terms.length})';
}
```

- [ ] **Step 4: Export it**

In `packages/chemcal_engine/lib/chemcal_engine.dart` add:
```dart
export 'src/gradient.dart';
```

- [ ] **Step 5: Run the tests and make sure they pass**

Run: `cd packages/chemcal_engine && dart test test/gradient_test.dart`
Expected: PASS, 9 tests.

- [ ] **Step 6: Commit**

```bash
git add -A
git commit -m "feat(engine): add Gradient for forward-mode uncertainty propagation"
```

---

## Task 4: Quantity arithmetic

**Files:**
- Create: `packages/chemcal_engine/lib/src/quantity.dart`
- Modify: `packages/chemcal_engine/lib/chemcal_engine.dart`
- Test: `packages/chemcal_engine/test/quantity_arithmetic_test.dart`

**Interfaces:**
- Consumes: `Dimension` (Task 2), `Gradient` (Task 3), `DimensionError`, `EvaluationError` (Task 1)
- Produces:
  - `class Quantity` with fields `double value` (SI base), `Dimension dimension`, `Gradient gradient`
  - `Quantity.exact(double value, [Dimension dimension])`
  - `Quantity.input({required double value, required Dimension dimension, required int id, required double standardUncertainty})`
  - `operator +`, `operator -`, `operator *`, `operator /`, `operator unary-`
  - `Quantity powNum(num exponent)` — constant exponent
  - `Quantity powQuantity(Quantity exponent)` — dimensionless base and exponent only
  - `double get standardUncertainty`
  - `double get relativeUncertainty`
  - `void checkFinite(String context)` — throws `EvaluationError` if value is NaN or infinite

- [ ] **Step 1: Write the failing test**

`packages/chemcal_engine/test/quantity_arithmetic_test.dart`:
```dart
import 'dart:math' as math;

import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

Quantity mass(double v, {double u = 0, int id = 1}) => u == 0
    ? Quantity.exact(v, Dimension.mass)
    : Quantity.input(
        value: v,
        dimension: Dimension.mass,
        id: id,
        standardUncertainty: u,
      );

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
        () => Quantity.exact(1, Dimension.mass) +
            Quantity.exact(1, Dimension.length),
        throwsA(
          isA<DimensionError>()
              .having((e) => e.message, 'message', contains('kg'))
              .having((e) => e.message, 'message', contains('m')),
        ),
      );
    });

    test('rejects subtracting different dimensions', () {
      expect(
        () => Quantity.exact(1, Dimension.mass) -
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
      // 1% and 2% -> sqrt(5)% approximately 2.236%
      final a = Quantity.input(
        value: 100,
        dimension: Dimension.dimensionless,
        id: 1,
        standardUncertainty: 1,
      );
      final b = Quantity.input(
        value: 200,
        dimension: Dimension.dimensionless,
        id: 2,
        standardUncertainty: 4,
      );
      final z = a * b;
      expect(z.relativeUncertainty, closeTo(math.sqrt(0.01 * 0.01 + 0.02 * 0.02), 1e-12));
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
        () => Quantity.exact(1, Dimension.mass) /
            Quantity.exact(0, Dimension.mass),
        throwsA(
          isA<EvaluationError>()
              .having((e) => e.message, 'message', contains('zero')),
        ),
      );
    });
  });

  group('powers', () {
    test('x squared uses the correct derivative 2x, not independence', () {
      // u(x^2) = |2x| * u(x) = 2*3*0.1 = 0.6
      final x = Quantity.input(
        value: 3,
        dimension: Dimension.dimensionless,
        id: 1,
        standardUncertainty: 0.1,
      );
      final z = x.powNum(2);
      expect(z.value, closeTo(9, 1e-12));
      expect(z.standardUncertainty, closeTo(0.6, 1e-12));
    });

    test('x times x agrees with x squared', () {
      final x = Quantity.input(
        value: 3,
        dimension: Dimension.dimensionless,
        id: 1,
        standardUncertainty: 0.1,
      );
      expect(
        (x * x).standardUncertainty,
        closeTo(x.powNum(2).standardUncertainty, 1e-12),
      );
    });

    test('square root halves the dimension', () {
      final z = Quantity.exact(4, Dimension.length).powNum(0.5);
      expect(z.value, closeTo(2, 1e-12));
      expect(z.dimension, Dimension.length.pow(0.5));
    });

    test('a dimensionless base accepts a fractional exponent', () {
      final re = Quantity.exact(10000, Dimension.dimensionless);
      expect(re.powNum(0.8).value, closeTo(math.pow(10000, 0.8), 1e-6));
    });

    test('negative power of zero is reported', () {
      expect(
        () => Quantity.exact(0, Dimension.dimensionless).powNum(-1),
        throwsA(isA<EvaluationError>()),
      );
    });

    test('a quantity exponent must be dimensionless', () {
      expect(
        () => Quantity.exact(2, Dimension.dimensionless)
            .powQuantity(Quantity.exact(2, Dimension.mass)),
        throwsA(isA<DimensionError>()),
      );
    });

    test('overflow to infinity is reported, not returned', () {
      expect(
        () => Quantity.exact(1e308, Dimension.dimensionless) *
            Quantity.exact(1e308, Dimension.dimensionless),
        throwsA(
          isA<EvaluationError>()
              .having((e) => e.message, 'message', contains('finite')),
        ),
      );
    });
  });

  test('unary minus negates the value and keeps the uncertainty', () {
    final x = mass(5, u: 0.5);
    final z = -x;
    expect(z.value, closeTo(-5, 1e-12));
    expect(z.standardUncertainty, closeTo(0.5, 1e-12));
  });

  test('relative uncertainty of an exact zero is zero, not NaN', () {
    expect(Quantity.exact(0).relativeUncertainty, 0.0);
  });
}
```

- [ ] **Step 2: Run it to make sure it fails**

Run: `cd packages/chemcal_engine && dart test test/quantity_arithmetic_test.dart`
Expected: FAIL — `Undefined name 'Quantity'`.

- [ ] **Step 3: Implement Quantity**

`packages/chemcal_engine/lib/src/quantity.dart`:
```dart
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
  Quantity.exact(this.value, [this.dimension = Dimension.dimensionless])
      : gradient = const _ExactGradientHolder().gradient;

  /// An independent input carrying its own standard uncertainty.
  Quantity.input({
    required this.value,
    required this.dimension,
    required int id,
    required double standardUncertainty,
  }) : gradient = Gradient.input(id, standardUncertainty);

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
    _requireSameDimension(other, 'add');
    return Quantity(
      value: value + other.value,
      dimension: dimension,
      gradient: Gradient.linear(1, gradient, 1, other.gradient),
    )..checkFinite('addition');
  }

  Quantity operator -(Quantity other) {
    _requireSameDimension(other, 'subtract');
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
        gradient: Gradient.linear(
          other.value,
          gradient,
          value,
          other.gradient,
        ),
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
      gradient: Gradient.linear(
        inv,
        gradient,
        -value * inv * inv,
        other.gradient,
      ),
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
      throw EvaluationError('cannot raise zero to the negative power $exponent');
    }
    if (value < 0 && exponent != exponent.truncate()) {
      throw EvaluationError(
        'cannot raise the negative value $value to the fractional power '
        '$exponent',
      );
    }
    final result = math.pow(value, exponent).toDouble();
    // d(x^n) = n x^(n-1) dx
    final derivative = value == 0
        ? 0.0
        : exponent.toDouble() * result / value;
    return Quantity(
      value: result,
      dimension: newDimension,
      gradient: gradient.chain(derivative),
    )..checkFinite('exponentiation');
  }

  /// Raises this quantity to a quantity [exponent]; both must be
  /// dimensionless, because a varying exponent on a dimensional base has no
  /// consistent dimension.
  Quantity powQuantity(Quantity exponent) {
    if (!exponent.dimension.isDimensionless) {
      throw DimensionError(
        'an exponent must be dimensionless, but it has dimension '
        '${exponent.dimension.symbolic}',
      );
    }
    if (exponent.gradient.isExact) {
      return powNum(exponent.value);
    }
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

  void _requireSameDimension(Quantity other, String verb) {
    if (dimension != other.dimension) {
      throw DimensionError(
        'cannot $verb ${other.dimension.symbolic} to ${dimension.symbolic}: '
        'both terms must have the same dimension',
      );
    }
  }

  @override
  String toString() =>
      'Quantity($value ± $standardUncertainty ${dimension.symbolic})';
}

/// Holder so `Quantity.exact` can stay a non-factory constructor while
/// reusing the shared exact gradient.
class _ExactGradientHolder {
  const _ExactGradientHolder();
  Gradient get gradient => Gradient.exact();
}
```

- [ ] **Step 4: Simplify the exact-gradient holder**

The `_ExactGradientHolder` indirection exists only because a non-factory
constructor cannot call a factory in its initializer list. Replace
`Quantity.exact` with a factory and delete the holder class:
```dart
  factory Quantity.exact(
    double value, [
    Dimension dimension = Dimension.dimensionless,
  ]) =>
      Quantity(
        value: value,
        dimension: dimension,
        gradient: Gradient.exact(),
      );
```
Make `Quantity.input` a factory for the same reason. Delete
`class _ExactGradientHolder`.

- [ ] **Step 5: Export it**

In `packages/chemcal_engine/lib/chemcal_engine.dart` add:
```dart
export 'src/quantity.dart';
```

- [ ] **Step 6: Run the tests and make sure they pass**

Run: `cd packages/chemcal_engine && dart test test/quantity_arithmetic_test.dart`
Expected: PASS, 17 tests.

- [ ] **Step 7: Run the whole suite and the analyzer**

Run: `cd packages/chemcal_engine && dart test && dart analyze`
Expected: all tests PASS, `No issues found!`

- [ ] **Step 8: Commit**

```bash
git add -A
git commit -m "feat(engine): add Quantity with dimensional checking and AD uncertainty"
```

---

## Task 5: Quantity maths functions

**Files:**
- Create: `packages/chemcal_engine/lib/src/quantity_math.dart`
- Modify: `packages/chemcal_engine/lib/chemcal_engine.dart`
- Test: `packages/chemcal_engine/test/quantity_math_test.dart`

**Interfaces:**
- Consumes: `Quantity`, `Dimension`, `Gradient`, `EvaluationError`, `DimensionError`
- Produces, as top-level functions in `quantity_math.dart`:
  - `Quantity qSqrt(Quantity x)`, `qExp`, `qLn`, `qLog10`, `qAbs`
  - `Quantity qSin(Quantity x)`, `qCos`, `qTan`, `qAsin`, `qAcos`, `qAtan`
  - `Quantity qSinh`, `qCosh`, `qTanh`
  - `Quantity qMin(Quantity a, Quantity b)`, `qMax`
  - `Quantity qFloor(Quantity x)`, `qCeil`, `qRound`
  - `const Dimension angleDimension = Dimension.dimensionless;` — radians are dimensionless in SI; the unit registry (Task 7) maps `deg` to a factor of π/180

- [ ] **Step 1: Write the failing test**

`packages/chemcal_engine/test/quantity_math_test.dart`:
```dart
import 'dart:math' as math;

import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

Quantity plain(double v, {double u = 0, int id = 1}) => u == 0
    ? Quantity.exact(v)
    : Quantity.input(
        value: v,
        dimension: Dimension.dimensionless,
        id: id,
        standardUncertainty: u,
      );

void main() {
  group('sqrt', () {
    test('halves the dimension and applies the right derivative', () {
      // u(sqrt(x)) = u(x) / (2 sqrt(x)) = 0.1 / (2*2) = 0.025
      final x = Quantity.input(
        value: 4,
        dimension: Dimension.length,
        id: 1,
        standardUncertainty: 0.1,
      );
      final z = qSqrt(x);
      expect(z.value, closeTo(2, 1e-12));
      expect(z.standardUncertainty, closeTo(0.025, 1e-12));
      expect(z.dimension, Dimension.length.pow(0.5));
    });

    test('rejects a negative argument by name', () {
      expect(
        () => qSqrt(plain(-1)),
        throwsA(
          isA<EvaluationError>()
              .having((e) => e.message, 'message', contains('sqrt')),
        ),
      );
    });
  });

  group('ln', () {
    test('requires a dimensionless argument', () {
      expect(
        () => qLn(Quantity.exact(2, Dimension.mass)),
        throwsA(
          isA<DimensionError>()
              .having((e) => e.message, 'message', contains('ln')),
        ),
      );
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
    expect(
      qLog10(x).standardUncertainty,
      closeTo(1 / (100 * math.ln10), 1e-12),
    );
  });

  test('exp derivative is exp(x) and the argument must be dimensionless', () {
    final x = plain(1, u: 0.01);
    expect(qExp(x).value, closeTo(math.e, 1e-12));
    expect(qExp(x).standardUncertainty, closeTo(math.e * 0.01, 1e-12));
    expect(
      () => qExp(Quantity.exact(1, Dimension.temperature)),
      throwsA(isA<DimensionError>()),
    );
  });

  test('abs keeps the dimension and the magnitude of the uncertainty', () {
    final x = Quantity.input(
      value: -3,
      dimension: Dimension.mass,
      id: 1,
      standardUncertainty: 0.2,
    );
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
      expect(
        () => qTan(plain(math.pi / 2)),
        throwsA(isA<EvaluationError>()),
      );
    });

    test('asin rejects arguments outside [-1, 1]', () {
      expect(() => qAsin(plain(1.5)), throwsA(isA<EvaluationError>()));
      expect(() => qAcos(plain(-1.5)), throwsA(isA<EvaluationError>()));
    });

    test('trigonometric arguments must be dimensionless', () {
      expect(
        () => qSin(Quantity.exact(1, Dimension.length)),
        throwsA(isA<DimensionError>()),
      );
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
        () => qMin(
          Quantity.exact(1, Dimension.mass),
          Quantity.exact(1, Dimension.length),
        ),
        throwsA(isA<DimensionError>()),
      );
    });
  });

  group('rounding', () {
    test('floor, ceil and round discard the uncertainty, which is correct', () {
      // A rounded value is a step function: its derivative is zero almost
      // everywhere, so the propagated uncertainty is genuinely zero.
      final x = plain(2.7, u: 0.1);
      expect(qFloor(x).value, closeTo(2, 1e-12));
      expect(qCeil(x).value, closeTo(3, 1e-12));
      expect(qRound(x).value, closeTo(3, 1e-12));
      expect(qRound(x).standardUncertainty, 0.0);
    });

    test('require a dimensionless argument', () {
      expect(
        () => qRound(Quantity.exact(1, Dimension.mass)),
        throwsA(isA<DimensionError>()),
      );
    });
  });
}
```

- [ ] **Step 2: Run it to make sure it fails**

Run: `cd packages/chemcal_engine && dart test test/quantity_math_test.dart`
Expected: FAIL — `Undefined name 'qSqrt'`.

- [ ] **Step 3: Implement the maths functions**

`packages/chemcal_engine/lib/src/quantity_math.dart`:
```dart
import 'dart:math' as math;

import 'dimension.dart';
import 'errors.dart';
import 'gradient.dart';
import 'quantity.dart';

/// Radians are dimensionless in SI. The unit registry maps `deg` to a
/// factor of pi/180 so degrees convert on entry.
const Dimension angleDimension = Dimension.dimensionless;

void _requireDimensionless(Quantity x, String function) {
  if (!x.dimension.isDimensionless) {
    throw DimensionError(
      'the argument of $function must be dimensionless, but it has dimension '
      '${x.dimension.symbolic}',
    );
  }
}

Quantity _chained(
  Quantity x,
  double value,
  double derivative,
  String context, {
  Dimension? dimension,
}) =>
    Quantity(
      value: value,
      dimension: dimension ?? Dimension.dimensionless,
      gradient: x.gradient.chain(derivative),
    )..checkFinite(context);

Quantity qSqrt(Quantity x) {
  if (x.value < 0) {
    throw EvaluationError('sqrt of the negative value ${x.value}');
  }
  final root = math.sqrt(x.value);
  return Quantity(
    value: root,
    dimension: x.dimension.pow(0.5),
    gradient: x.gradient.chain(root == 0 ? 0 : 0.5 / root),
  )..checkFinite('sqrt');
}

Quantity qExp(Quantity x) {
  _requireDimensionless(x, 'exp');
  final value = math.exp(x.value);
  return _chained(x, value, value, 'exp');
}

Quantity qLn(Quantity x) {
  _requireDimensionless(x, 'ln');
  if (x.value <= 0) {
    throw EvaluationError('ln of the non-positive value ${x.value}');
  }
  return _chained(x, math.log(x.value), 1 / x.value, 'ln');
}

Quantity qLog10(Quantity x) {
  _requireDimensionless(x, 'log10');
  if (x.value <= 0) {
    throw EvaluationError('log10 of the non-positive value ${x.value}');
  }
  return _chained(
    x,
    math.log(x.value) / math.ln10,
    1 / (x.value * math.ln10),
    'log10',
  );
}

Quantity qAbs(Quantity x) => Quantity(
      value: x.value.abs(),
      dimension: x.dimension,
      gradient: x.gradient.chain(x.value < 0 ? -1 : 1),
    );

Quantity qSin(Quantity x) {
  _requireDimensionless(x, 'sin');
  return _chained(x, math.sin(x.value), math.cos(x.value), 'sin');
}

Quantity qCos(Quantity x) {
  _requireDimensionless(x, 'cos');
  return _chained(x, math.cos(x.value), -math.sin(x.value), 'cos');
}

Quantity qTan(Quantity x) {
  _requireDimensionless(x, 'tan');
  final c = math.cos(x.value);
  if (c.abs() < 1e-15) {
    throw EvaluationError('tan is undefined at ${x.value}');
  }
  return _chained(x, math.tan(x.value), 1 / (c * c), 'tan');
}

Quantity qAsin(Quantity x) {
  _requireDimensionless(x, 'asin');
  if (x.value < -1 || x.value > 1) {
    throw EvaluationError('asin requires an argument in [-1, 1], got ${x.value}');
  }
  if (x.value.abs() == 1) {
    throw EvaluationError('asin derivative is undefined at ${x.value}');
  }
  return _chained(
    x,
    math.asin(x.value),
    1 / math.sqrt(1 - x.value * x.value),
    'asin',
  );
}

Quantity qAcos(Quantity x) {
  _requireDimensionless(x, 'acos');
  if (x.value < -1 || x.value > 1) {
    throw EvaluationError('acos requires an argument in [-1, 1], got ${x.value}');
  }
  if (x.value.abs() == 1) {
    throw EvaluationError('acos derivative is undefined at ${x.value}');
  }
  return _chained(
    x,
    math.acos(x.value),
    -1 / math.sqrt(1 - x.value * x.value),
    'acos',
  );
}

Quantity qAtan(Quantity x) {
  _requireDimensionless(x, 'atan');
  return _chained(x, math.atan(x.value), 1 / (1 + x.value * x.value), 'atan');
}

Quantity qSinh(Quantity x) {
  _requireDimensionless(x, 'sinh');
  final e = math.exp(x.value);
  final em = math.exp(-x.value);
  return _chained(x, (e - em) / 2, (e + em) / 2, 'sinh');
}

Quantity qCosh(Quantity x) {
  _requireDimensionless(x, 'cosh');
  final e = math.exp(x.value);
  final em = math.exp(-x.value);
  return _chained(x, (e + em) / 2, (e - em) / 2, 'cosh');
}

Quantity qTanh(Quantity x) {
  _requireDimensionless(x, 'tanh');
  final e = math.exp(x.value);
  final em = math.exp(-x.value);
  final t = (e - em) / (e + em);
  return _chained(x, t, 1 - t * t, 'tanh');
}

Quantity qMin(Quantity a, Quantity b) {
  _requireSame(a, b, 'min');
  return a.value <= b.value ? a : b;
}

Quantity qMax(Quantity a, Quantity b) {
  _requireSame(a, b, 'max');
  return a.value >= b.value ? a : b;
}

void _requireSame(Quantity a, Quantity b, String function) {
  if (a.dimension != b.dimension) {
    throw DimensionError(
      'the arguments of $function must have the same dimension, got '
      '${a.dimension.symbolic} and ${b.dimension.symbolic}',
    );
  }
}

/// Rounding is a step function, so its derivative is zero almost
/// everywhere and the propagated uncertainty is genuinely zero.
Quantity _stepped(Quantity x, double value, String function) {
  _requireDimensionless(x, function);
  return Quantity(
    value: value,
    dimension: Dimension.dimensionless,
    gradient: Gradient.exact(),
  );
}

Quantity qFloor(Quantity x) => _stepped(x, x.value.floorToDouble(), 'floor');
Quantity qCeil(Quantity x) => _stepped(x, x.value.ceilToDouble(), 'ceil');
Quantity qRound(Quantity x) => _stepped(x, x.value.roundToDouble(), 'round');
```

- [ ] **Step 4: Export it**

In `packages/chemcal_engine/lib/chemcal_engine.dart` add:
```dart
export 'src/quantity_math.dart';
```

- [ ] **Step 5: Run the tests and make sure they pass**

Run: `cd packages/chemcal_engine && dart test test/quantity_math_test.dart`
Expected: PASS, 17 tests.

- [ ] **Step 6: Run the whole suite and the analyzer**

Run: `cd packages/chemcal_engine && dart test && dart analyze`
Expected: all PASS, `No issues found!`

- [ ] **Step 7: Commit**

```bash
git add -A
git commit -m "feat(engine): add maths functions with derivative-correct uncertainty"
```

---

## Remaining tasks

Tasks 6 through 16 follow in `2026-11-09-chemcal-engine-part2.md`, written
in the same step-by-step form:

| Task | Deliverable |
|---|---|
| 6 | `Unit` with factor and offset; affine temperature conversion and delta units |
| 7 | Compound unit expression parser and `UnitRegistry` (`kg/m3`, `Pa*s`, `kJ/(kg*K)`) |
| 8 | IUPAC/CIAAW 2021 element table with atomic weights and uncertainties |
| 9 | Chemical formula parser: nested groups, hydrates, charges, error positions |
| 10 | Molar mass with per-element count aggregation before propagation |
| 11 | Expression lexer, AST and Pratt parser with depth and node caps |
| 12 | Evaluator: variables, CODATA constants, functions, `MW("…")` |
| 13 | `Formula` model and symbolic isolation of a single-occurrence unknown |
| 14 | Brent solver with implicit-function-theorem uncertainty |
| 15 | Monte Carlo verification of propagated uncertainty |
| 16 | Public API surface and end-to-end integration tests |
