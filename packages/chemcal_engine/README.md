# chemcal_engine

The calculation engine behind ChemCal. Pure Dart, with no Flutter dependency,
so the whole suite runs with `dart test` in seconds and needs no emulator.

It evaluates chemical and engineering formulas with three guarantees:

- **Units are checked.** `kg + m` is rejected when the formula is written,
  and inputs in any registered unit (`mm`, `cP`, `psi`, `°C`) are converted
  automatically.
- **Uncertainty is propagated.** Every result carries a standard uncertainty
  computed by forward-mode automatic differentiation (GUM first order).
  This is verified against Monte Carlo simulation in `test/monte_carlo_test.dart`.
- **Any variable can be the unknown.** Formulas are rearranged symbolically
  when possible and solved numerically (Brent's method) otherwise, so
  implicit equations such as Colebrook–White work like any other formula.

## Three things a caller must know

1. **Values are SI internally.** `Quantity.value` is always in SI base
   units. Convert with a `Unit` at the edges; `SolveResult.value` is already
   in the requested display unit.
2. **Inputs are assumed independent.** Correlated inputs are not modelled.
3. **Affine units only convert at the edges.** `°C` and `°F` can be used for
   a variable, but cannot appear inside a compound unit. Write specific heat
   as `kJ/(kg*Δ°C)` or `kJ/(kg*K)`, never `kJ/(kg*°C)`.
4. **Temperatures and temperature differences are different kinds.** A
   variable declared in a Δ unit is a difference; any other temperature
   unit, including plain K, is absolute. The engine refuses to mix them,
   both when a formula is written and when values are entered.
5. **Every answer is checked.** Rearranged answers are substituted back
   and numeric roots are checked against poles. A `SolveResult.note`
   flags when another root may exist.

## Example

```dart
import 'package:chemcal_engine/chemcal_engine.dart';

final reynolds = Formula.parse(
  name: 'Reynolds number',
  source: 'Re = rho * v * D / mu',
  variables: const [
    VariableSpec(symbol: 'Re', unit: '1'),
    VariableSpec(symbol: 'rho', unit: 'kg/m3'),
    VariableSpec(symbol: 'v', unit: 'm/s'),
    VariableSpec(symbol: 'D', unit: 'm'),
    VariableSpec(symbol: 'mu', unit: 'Pa*s'),
  ],
);

final r = solveFormula(reynolds, 'Re', const {
  'rho': InputValue(998, uncertainty: 2),
  'v': InputValue(2, uncertainty: 0.02),
  'D': InputValue(50, unit: 'mm'),
  'mu': InputValue(1, unit: 'cP'),
});
print('${r.value} ± ${r.uncertainty}'); // ≈ 99800 ± 1018 (round for display)
```

Chemical species work inside formulas: `m = n * MW("CuSO4·5H2O")`.

Correlations published in non-SI units are written with `inUnit` and
`fromUnit`, e.g. Antoine:
`log10(inUnit(P, "mmHg")) = A - B / (C + inUnit(T, "°C"))`.

## Data sources

- **Atomic weights:** CIAAW Standard Atomic Weights (2021 report, with the
  2024 revisions for Gd, Lu and Zr). Generated from
  `tool/ciaaw_atomic_weights.csv` by `tool/generate_element_table.py`; after
  regenerating, run `dart format lib/src/element_table.dart`.
  Interval elements use the CIAAW conventional value with an uncertainty
  reaching the farther end of the published interval, which is conservative.
- **Physical constants:** CODATA 2022. All provided constants are exact
  under the 2019 SI and carry zero uncertainty.
