import 'dart:math' as math;

import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

final idealGas = Formula.parse(
  name: 'Ideal gas law',
  source: 'P * V = n * R * T',
  variables: const [
    VariableSpec(symbol: 'P', unit: 'Pa'),
    VariableSpec(symbol: 'V', unit: 'm3'),
    VariableSpec(symbol: 'n', unit: 'mol'),
    VariableSpec(symbol: 'T', unit: 'K'),
  ],
);

final colebrook = Formula.parse(
  name: 'Colebrook–White',
  source: '1/sqrt(f) = -2 * log10(eps/(3.7*D) + 2.51/(Re*sqrt(f)))',
  variables: const [
    VariableSpec(symbol: 'f', unit: '1', defaultValue: 0.02),
    VariableSpec(symbol: 'eps', unit: 'm'),
    VariableSpec(symbol: 'D', unit: 'm'),
    VariableSpec(symbol: 'Re', unit: '1'),
  ],
);

void main() {
  test('an explicit unknown is solved by isolation', () {
    final r = solveFormula(idealGas, 'T', const {
      'P': InputValue(101325),
      'V': InputValue(22.414, unit: 'L'),
      'n': InputValue(1),
    });
    expect(r.method, SolveMethod.isolated);
    expect(r.value, closeTo(273.150371, 1e-5));
  });

  test('the answer can be shown in an affine unit', () {
    final r = solveFormula(
      idealGas,
      'T',
      const {
        'P': InputValue(1, unit: 'atm'),
        'V': InputValue(22.414, unit: 'L'),
        'n': InputValue(1),
      },
      outputUnit: '°C',
    );
    expect(r.value, closeTo(0.0004, 1e-3));
    expect(r.unit.symbol, '°C');
  });

  test('inputs in degrees Celsius are converted before use', () {
    // Review Focus 1: 25 degC must be used as 298.15 K, not 25.
    final r = solveFormula(idealGas, 'P', const {
      'V': InputValue(1),
      'n': InputValue(1),
      'T': InputValue(25, unit: '°C'),
    });
    expect(r.value, closeTo(8.314462618 * 298.15, 1e-6));
  });

  test('an input unit of the wrong dimension is refused by name', () {
    expect(
      () => solveFormula(idealGas, 'T', const {
        'P': InputValue(1, unit: 'kg'),
        'V': InputValue(1),
        'n': InputValue(1),
      }),
      throwsA(isA<DimensionError>()
          .having((e) => e.message, 'message', contains('P'))),
    );
  });

  test('a missing input is named', () {
    expect(
      () => solveFormula(idealGas, 'T', const {
        'P': InputValue(1),
        'V': InputValue(1),
      }),
      throwsA(isA<EvaluationError>()
          .having((e) => e.message, 'message', contains('"n"'))),
    );
  });

  test('an unknown that is not a variable is named', () {
    expect(
      () => solveFormula(idealGas, 'Q', const {}),
      throwsA(isA<EvaluationError>()
          .having((e) => e.message, 'message', contains('"Q"'))),
    );
  });

  test('isolated uncertainty matches the analytic relative sum', () {
    // T = PV/(nR): relative uncertainties add in quadrature.
    final r = solveFormula(idealGas, 'T', const {
      'P': InputValue(101325, uncertainty: 1013.25), // 1%
      'V': InputValue(0.022414, uncertainty: 0.00044828), // 2%
      'n': InputValue(1),
    });
    expect(
      r.uncertainty / r.value,
      closeTo(math.sqrt(0.01 * 0.01 + 0.02 * 0.02), 1e-9),
    );
  });

  test('an implicit equation is solved numerically', () {
    final r = solveFormula(colebrook, 'f', const {
      'eps': InputValue(4.5e-5),
      'D': InputValue(0.1),
      'Re': InputValue(1e5),
    });
    expect(r.method, SolveMethod.numeric);
    expect(r.value, closeTo(0.0201203059, 1e-9));
  });

  test('numeric uncertainty agrees with a finite-difference estimate', () {
    const uRe = 2000.0;
    final r = solveFormula(colebrook, 'f', const {
      'eps': InputValue(4.5e-5),
      'D': InputValue(0.1),
      'Re': InputValue(1e5, uncertainty: uRe),
    });
    double fAt(double re) => solveFormula(colebrook, 'f', {
          'eps': const InputValue(4.5e-5),
          'D': const InputValue(0.1),
          'Re': InputValue(re),
        }).value;
    const h = 10.0;
    final slope = (fAt(1e5 + h) - fAt(1e5 - h)) / (2 * h);
    expect(r.uncertainty, closeTo((slope * uRe).abs(), 1e-8));
  });

  test('a solve with no solution says so instead of returning garbage', () {
    // Review Focus 2.
    final f = Formula.parse(
      name: 'No root',
      source: 'y = x^2 + 1',
      variables: const [
        VariableSpec(symbol: 'y', unit: '1'),
        VariableSpec(symbol: 'x', unit: '1'),
      ],
    );
    // x^2 + 1 = 0 has no real solution; isolation tries (y-1)^(1/2) of a
    // negative number and must fail loudly, never return NaN.
    expect(
      () => solveFormula(f, 'x', const {'y': InputValue(0)}),
      throwsA(isA<ChemCalError>()),
    );
  });

  test('molar mass inside a formula solves both ways', () {
    final f = Formula.parse(
      name: 'Mass from moles',
      source: 'm = n * MW("H2SO4")',
      variables: const [
        VariableSpec(symbol: 'm', unit: 'g'),
        VariableSpec(symbol: 'n', unit: 'mol'),
      ],
    );
    final m = solveFormula(f, 'm', const {'n': InputValue(0.5)});
    expect(m.value, closeTo(49.036, 1e-3));
    expect(m.uncertainty, greaterThan(0));
    final n = solveFormula(f, 'n', const {'m': InputValue(49.036)});
    expect(n.value, closeTo(0.5, 1e-6));
  });
}
