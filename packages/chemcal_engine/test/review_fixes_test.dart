// Regression tests for the final whole-branch review findings.
// Each group names the finding it pins.
import 'dart:math' as math;

import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

Formula f(String source, List<VariableSpec> variables) =>
    Formula.parse(name: 'test', source: source, variables: variables);

VariableSpec v(String symbol, String unit, {double? defaultValue}) =>
    VariableSpec(symbol: symbol, unit: unit, defaultValue: defaultValue);

void main() {
  group('C1: absolute temperature vs temperature difference', () {
    late final heat = f('Q = m * cp * dT', [
      v('Q', 'J'),
      v('m', 'kg'),
      v('cp', 'J/(kg*K)'),
      v('dT', 'ΔK'),
    ]);

    test('a difference variable refuses an absolute input unit', () {
      expect(
        () => solveFormula(heat, 'Q', const {
          'm': InputValue(1),
          'cp': InputValue(4184),
          'dT': InputValue(10, unit: '°C'),
        }),
        throwsA(isA<DimensionError>()
            .having((e) => e.message, 'message', contains('difference'))),
      );
    });

    test('a difference variable accepts a difference unit', () {
      final r = solveFormula(heat, 'Q', const {
        'm': InputValue(1),
        'cp': InputValue(4184),
        'dT': InputValue(10, unit: 'Δ°C'),
      });
      expect(r.value, closeTo(41840, 1e-6));
    });

    test('a difference result refuses an absolute output unit', () {
      expect(
        () => solveFormula(
          heat,
          'dT',
          const {
            'Q': InputValue(41840),
            'm': InputValue(1),
            'cp': InputValue(4184),
          },
          outputUnit: '°C',
        ),
        throwsA(isA<DimensionError>()),
      );
    });

    test('an absolute variable refuses a difference input unit', () {
      final gas = f('P * V = n * R * T',
          [v('P', 'Pa'), v('V', 'm3'), v('n', 'mol'), v('T', 'K')]);
      expect(
        () => solveFormula(gas, 'P', const {
          'V': InputValue(1),
          'n': InputValue(1),
          'T': InputValue(25, unit: 'Δ°C'),
        }),
        throwsA(isA<DimensionError>()),
      );
    });

    test('declaring a difference as an absolute temperature is caught', () {
      expect(
        () => f('dT = T2 - T1', [v('dT', '°C'), v('T2', '°C'), v('T1', '°C')]),
        throwsA(isA<DimensionError>()
            .having((e) => e.message, 'message', contains('Δ'))),
      );
    });

    test('subtracting a temperature from a difference is caught', () {
      expect(
        () => f('T = dT - T1', [v('T', '°C'), v('dT', 'Δ°C'), v('T1', '°C')]),
        throwsA(isA<DimensionError>()),
      );
    });

    late final rise =
        f('dT = T2 - T1', [v('dT', 'Δ°C'), v('T2', '°C'), v('T1', '°C')]);

    test('a correctly declared rise solves forwards', () {
      final r = solveFormula(rise, 'dT', const {
        'T2': InputValue(80),
        'T1': InputValue(20),
      });
      expect(r.value, closeTo(60, 1e-9));
    });

    test('and backwards, returning an absolute temperature', () {
      final r = solveFormula(rise, 'T2', const {
        'dT': InputValue(60),
        'T1': InputValue(20),
      });
      expect(r.value, closeTo(80, 1e-9));
    });

    test('an average of absolute temperatures is allowed', () {
      final mean = f(
          'Tm = (T1 + T2) / 2', [v('Tm', '°C'), v('T1', '°C'), v('T2', '°C')]);
      final r = solveFormula(mean, 'Tm', const {
        'T1': InputValue(20),
        'T2': InputValue(80),
      });
      expect(r.value, closeTo(50, 1e-9));
    });
  });

  group('C2: a pole is never reported as a root', () {
    test('1/(x - c) = 0 has no root', () {
      final pole = f('y = 1/(x - c) + 0*x',
          [v('y', '1'), v('x', '1', defaultValue: 3), v('c', '1')]);
      expect(
        () => solveFormula(pole, 'x', const {
          'y': InputValue(0),
          'c': InputValue(2.2),
        }),
        throwsA(isA<SolverError>()),
      );
    });

    test('tan(x) = 0 near pi/2 finds a real root, not the pole', () {
      final tangent =
          f('y = tan(x) + 0*x', [v('y', '1'), v('x', '1', defaultValue: 1.5)]);
      final r = solveFormula(tangent, 'x', const {'y': InputValue(0)});
      expect(math.tan(r.value).abs(), lessThan(1e-9));
      expect((r.value - math.pi / 2).abs(), greaterThan(0.1));
    });
  });

  group('C3: an isolated answer is checked by substitution', () {
    test('sqrt(x) = -2 has no real solution', () {
      expect(
        () => solveFormula(f('y = sqrt(x)', [v('y', '1'), v('x', '1')]), 'x',
            const {'y': InputValue(-2)}),
        throwsA(isA<ChemCalError>()),
      );
    });

    test('x^0.5 = -3 has no real solution', () {
      expect(
        () => solveFormula(f('y = x^0.5', [v('y', '1'), v('x', '1')]), 'x',
            const {'y': InputValue(-3)}),
        throwsA(isA<ChemCalError>()),
      );
    });

    test('reverse flow through an orifice is not given a pressure drop', () {
      final orifice = f('Q = Cd * A * sqrt(2 * dP / rho)', [
        v('Q', 'm3/s'),
        v('Cd', '1'),
        v('A', 'm2'),
        v('dP', 'Pa'),
        v('rho', 'kg/m3'),
      ]);
      expect(
        () => solveFormula(orifice, 'dP', const {
          'Q': InputValue(-0.01),
          'Cd': InputValue(0.6),
          'A': InputValue(0.001),
          'rho': InputValue(1000),
        }),
        throwsA(isA<ChemCalError>()),
      );
    });
  });

  group('I5: odd roots of negative numbers', () {
    test('x^3 = -8 gives -2', () {
      final r = solveFormula(f('y = x^3', [v('y', '1'), v('x', '1')]), 'x',
          const {'y': InputValue(-8)});
      expect(r.value, closeTo(-2, 1e-9));
    });
  });

  group('I5b: an error in the known inputs is reported as itself', () {
    test('a zero divisor among the inputs says division by zero', () {
      final re = f('Re = rho * v * D / mu', [
        v('Re', '1'),
        v('rho', 'kg/m3'),
        v('v', 'm/s'),
        v('D', 'm'),
        v('mu', 'Pa*s')
      ]);
      expect(
        () => solveFormula(re, 'Re', const {
          'rho': InputValue(998),
          'v': InputValue(2),
          'D': InputValue(0.05),
          'mu': InputValue(0),
        }),
        throwsA(isA<EvaluationError>()
            .having((e) => e.message, 'message', contains('division by zero'))),
      );
    });
  });

  group('I6: even powers have two roots', () {
    late final square = f('y = (x - 10)^2', [v('y', '1'), v('x', '1')]);

    test('with no guess, the principal root is returned with a note', () {
      final r = solveFormula(square, 'x', const {'y': InputValue(4)});
      expect(r.value, closeTo(12, 1e-9));
      expect(r.note, contains('another solution'));
    });

    test('a guess selects the nearer root', () {
      final r = solveFormula(square, 'x', const {'y': InputValue(4)}, guess: 8);
      expect(r.value, closeTo(8, 1e-9));
    });

    test('a default value acts as the guess', () {
      final withDefault =
          f('y = (x - 10)^2', [v('y', '1'), v('x', '1', defaultValue: 7)]);
      final r = solveFormula(withDefault, 'x', const {'y': InputValue(4)});
      expect(r.value, closeTo(8, 1e-9));
    });

    test('an unambiguous isolation carries no note', () {
      final r = solveFormula(f('y = 2 * x', [v('y', '1'), v('x', '1')]), 'x',
          const {'y': InputValue(4)});
      expect(r.note, isNull);
    });
  });

  group('I7: tiny roots keep relative precision', () {
    test('a root of 1.234e-11 is found to 1e-10 relative', () {
      final tiny = f('y = x + 0*x - c',
          [v('y', '1'), v('x', '1', defaultValue: 1e-11), v('c', '1')]);
      final r = solveFormula(tiny, 'x', const {
        'y': InputValue(0),
        'c': InputValue(1.234e-11),
      });
      expect((r.value - 1.234e-11).abs() / 1.234e-11, lessThan(1e-10));
    });
  });

  group('I7b: brent tolerance is relative, not absolute', () {
    test('a nonlinear root near 1e-11 keeps 1e-10 relative precision', () {
      const c = 1.234e-11;
      final root = brent((x) => x * x - c * c, 1e-12, 2e-11);
      expect((root - c).abs() / c, lessThan(1e-10));
    });
  });

  group('I1: huge expressions are refused, never a stack overflow', () {
    test('50,000 terms', () {
      final huge = List.filled(50000, 'x').join('+');
      expect(() => parseExpression(huge), throwsA(isA<LimitExceededError>()));
    });

    test('a huge equation', () {
      final huge = 'y = ${List.filled(50000, 'x').join('*')}';
      expect(() => parseEquation(huge), throwsA(isA<LimitExceededError>()));
    });
  });

  group('I2: ambiguous ion notation', () {
    test('digits directly before a charge sign are ambiguous', () {
      for (final s in ['Fe3+', 'SO42-', 'Ca2+', 'NH4+']) {
        expect(
          () => ChemicalFormula.parse(s),
          throwsA(isA<FormulaSyntaxError>()
              .having((e) => e.message, 'message', contains('ambiguous'))),
          reason: s,
        );
      }
    });

    test('caret notation is unambiguous', () {
      final iron = ChemicalFormula.parse('Fe^3+');
      expect(iron.composition, {'Fe': 1});
      expect(iron.charge, 3);
      final ammonium = ChemicalFormula.parse('NH4^+');
      expect(ammonium.composition, {'N': 1, 'H': 4});
      expect(ammonium.charge, 1);
    });

    test('an ion molar mass accounts for its electrons', () {
      const electron = 5.485799090441e-4; // g/mol, CODATA 2022
      final neutral = molarMassGramsPerMole(ChemicalFormula.parse('SO4'));
      final ion = molarMassGramsPerMole(ChemicalFormula.parse('SO4^2-'));
      expect(ion - neutral, closeTo(2 * electron, 1e-12));
      final cation = molarMassGramsPerMole(ChemicalFormula.parse('Na^+'));
      expect(molarMassGramsPerMole(ChemicalFormula.parse('Na')) - cation,
          closeTo(electron, 1e-12));
    });
  });

  group('M3 (re-graded Important): empty hydrate segments', () {
    test('a separator must be followed and preceded by a group', () {
      for (final s in ['CuSO4·5', 'H2O·', '·H2O', 'H2O..H2O']) {
        expect(
            () => ChemicalFormula.parse(s), throwsA(isA<FormulaSyntaxError>()),
            reason: s);
      }
    });
  });

  group('I3: unknown element symbols in chemistry functions', () {
    test('massFrac and atomCount reject an unknown element', () {
      expect(
          () => evaluate(parseExpression('massFrac("NaCl", "CL")'), const {}),
          throwsA(isA<UnknownElementError>()));
      expect(
          () => evaluate(parseExpression('atomCount("H2O", "Zz")'), const {}),
          throwsA(isA<UnknownElementError>()));
    });

    test('a real element absent from the formula is zero', () {
      expect(evaluate(parseExpression('massFrac("H2O", "Fe")'), const {}).value,
          0);
    });
  });

  group('I4: infinite derivatives are not reported as zero uncertainty', () {
    Quantity uncertainZero() => Quantity.input(
        value: 0,
        dimension: Dimension.dimensionless,
        id: 1,
        standardUncertainty: 0.01);

    test('sqrt at an uncertain zero', () {
      expect(() => qSqrt(uncertainZero()), throwsA(isA<EvaluationError>()));
      expect(qSqrt(Quantity.exact(0)).value, 0);
    });

    test('a fractional power at an uncertain zero', () {
      expect(
          () => uncertainZero().powNum(0.5), throwsA(isA<EvaluationError>()));
      expect(uncertainZero().powNum(2).standardUncertainty, 0);
    });
  });

  group('I8: correlations written in non-SI units', () {
    test('inUnit gives the number a quantity has in a unit', () {
      final t = Quantity.input(
          value: 373.15,
          dimension: Dimension.temperature,
          id: 1,
          standardUncertainty: 0.5);
      final c = evaluate(parseExpression('inUnit(T, "°C")'), {'T': t});
      expect(c.value, closeTo(100, 1e-9));
      expect(c.standardUncertainty, closeTo(0.5, 1e-12));
      expect(c.dimension.isDimensionless, isTrue);
    });

    test('inUnit checks the dimension', () {
      expect(
        () => evaluate(parseExpression('inUnit(m, "°C")'),
            {'m': Quantity.exact(1, Dimension.mass)}),
        throwsA(isA<DimensionError>()),
      );
    });

    test('fromUnit turns a number into a quantity', () {
      final p = evaluate(parseExpression('fromUnit(760, "Torr")'), const {});
      expect(p.value, closeTo(101325, 1e-9));
      // The conventional mmHg is a slightly different unit from the torr.
      final hg = evaluate(parseExpression('fromUnit(760, "mmHg")'), const {});
      expect(hg.value, closeTo(760 * 133.322387415, 1e-9));
    });

    late final antoine =
        f('log10(inUnit(P, "mmHg")) = A - B / (C + inUnit(T, "°C"))', [
      v('P', 'mmHg'),
      v('A', '1'),
      v('B', '1'),
      v('C', '1'),
      v('T', '°C'),
    ]);
    const water = {
      'A': InputValue(8.07131),
      'B': InputValue(1730.63),
      'C': InputValue(233.426),
    };

    test('Antoine vapour pressure of water at 100 °C is about 760 mmHg', () {
      final r =
          solveFormula(antoine, 'P', {...water, 'T': const InputValue(100)});
      expect(r.value, closeTo(760.09, 0.05));
    });

    test('and the boiling point at 760 mmHg is about 100 °C', () {
      final r =
          solveFormula(antoine, 'T', {...water, 'P': const InputValue(760)});
      expect(r.value, closeTo(99.997, 0.01));
    });
  });

  group('Plan 3 review: a root next to a pole is still found', () {
    test('CSTR conversion, written with the pole at X = 1', () {
      final cstr = f('V = v0 * X / (k * (1 - X))',
          [v('V', 'm3'), v('v0', 'm3/s'), v('X', '1'), v('k', 's^-1')]);
      final r = solveFormula(cstr, 'X', const {
        'V': InputValue(0.0546448087431694),
        'v0': InputValue(1.6666666666666666e-4),
        'k': InputValue(0.0122),
      });
      expect(r.value, closeTo(0.8, 1e-9));
    });

    test('from a starting value on the same grid', () {
      final cstr = f('V = v0 * X / (k * (1 - X))',
          [v('V', 'm3'), v('v0', 'm3/s'), v('X', '1', defaultValue: 0.5), v('k', 's^-1')]);
      final r = solveFormula(cstr, 'X', const {
        'V': InputValue(0.0546448087431694),
        'v0': InputValue(1.6666666666666666e-4),
        'k': InputValue(0.0122),
      });
      expect(r.value, closeTo(0.8, 1e-9));
    });
  });
}
