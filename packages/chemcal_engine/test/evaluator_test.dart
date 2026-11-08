import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

Quantity eval(String s, [Map<String, Quantity> vars = const {}]) =>
    evaluate(parseExpression(s), vars);

void main() {
  group('arithmetic', () {
    test('respects precedence', () {
      expect(eval('2 + 3 * 4').value, 14);
      expect(eval('-2 ^ 2').value, -4);
      expect(eval('2 ^ 3 ^ 2').value, 512);
    });

    test('uses variables in SI units', () {
      final v = {
        'rho': Quantity.exact(998, Dimension.mass / Dimension.length.pow(3)),
        'v': Quantity.exact(2, Dimension.length / Dimension.time),
        'D': Quantity.exact(0.05, Dimension.length),
        'mu': Quantity.exact(
            1e-3, Dimension.mass / Dimension.length / Dimension.time),
      };
      final re = eval('rho * v * D / mu', v);
      expect(re.value, closeTo(99800, 1e-6));
      expect(re.dimension.isDimensionless, isTrue);
    });
  });

  group('constants', () {
    test('the gas constant is SI-exact', () {
      final r = eval('R');
      expect(r.value, 8.314462618);
      expect(r.standardUncertainty, 0.0);
      expect(
        r.dimension,
        const Dimension(
            mass: 2, length: 4, time: -4, amount: -2, temperature: -2),
      );
    });

    test('the other constants are present', () {
      expect(eval('N_A').value, 6.02214076e23);
      expect(eval('k_B').value, 1.380649e-23);
      expect(eval('g0').value, 9.80665);
      expect(eval('pi').value, closeTo(3.141592653589793, 1e-15));
      expect(eval('F').value, closeTo(96485.33212, 1e-4));
    });

    test('a variable shadows a constant of the same name', () {
      final r = eval('R', {'R': Quantity.exact(47, Dimension.dimensionless)});
      expect(r.value, 47);
    });
  });

  group('functions', () {
    test('maths functions dispatch', () {
      expect(eval('sqrt(16)').value, 4);
      expect(eval('ln(exp(2))').value, closeTo(2, 1e-12));
      expect(eval('log10(1000)').value, closeTo(3, 1e-12));
      expect(eval('max(2, 7)').value, 7);
      expect(eval('abs(-3)').value, 3);
    });

    test('log is refused because it is ambiguous', () {
      expect(
        () => eval('log(10)'),
        throwsA(isA<EvaluationError>()
            .having((e) => e.message, 'message', contains('ln'))
            .having((e) => e.message, 'message', contains('log10'))),
      );
    });

    test('the wrong number of arguments is named', () {
      expect(
        () => eval('sqrt(1, 2)'),
        throwsA(isA<EvaluationError>()
            .having((e) => e.message, 'message', contains('sqrt'))),
      );
    });

    test('an unknown function is named', () {
      expect(
        () => eval('frobnicate(1)'),
        throwsA(isA<EvaluationError>()
            .having((e) => e.message, 'message', contains('frobnicate'))),
      );
    });
  });

  group('chemistry functions', () {
    test('MW returns molar mass in kg/mol with uncertainty', () {
      final mw = eval('MW("H2SO4")');
      expect(mw.value, closeTo(0.098072, 1e-6));
      expect(mw.dimension, molarMassDimension);
      expect(mw.standardUncertainty, greaterThan(0));
    });

    test('MW links into an equation with units', () {
      final n = Quantity.exact(0.5, Dimension.amount);
      final m = eval('n * MW("H2SO4")', {'n': n});
      expect(m.dimension, Dimension.mass);
      expect(m.value * 1000, closeTo(49.036, 1e-3));
    });

    test('massFrac and atomCount', () {
      expect(eval('massFrac("H2O", "H")').value, closeTo(0.1119, 1e-4));
      expect(eval('atomCount("C6H12O6", "H")').value, 12);
    });

    test('a chemistry function needs a quoted formula', () {
      expect(
        () => eval('MW(x)', {'x': Quantity.exact(1)}),
        throwsA(isA<EvaluationError>()
            .having((e) => e.message, 'message', contains('quoted'))),
      );
    });

    test('a bad formula inside MW surfaces the parser error', () {
      expect(() => eval('MW("Xx2")'), throwsA(isA<UnknownElementError>()));
    });
  });

  group('errors a user would otherwise trust as numbers', () {
    test('an unknown name is reported', () {
      expect(
        () => eval('a + 1'),
        throwsA(isA<EvaluationError>()
            .having((e) => e.message, 'message', contains('"a"'))),
      );
    });

    test('domain errors are reported, never returned as NaN', () {
      expect(() => eval('ln(0)'), throwsA(isA<EvaluationError>()));
      expect(() => eval('ln(-1)'), throwsA(isA<EvaluationError>()));
      expect(() => eval('sqrt(-1)'), throwsA(isA<EvaluationError>()));
      expect(() => eval('0 ^ -1'), throwsA(isA<EvaluationError>()));
      expect(() => eval('1 / 0'), throwsA(isA<EvaluationError>()));
      expect(() => eval('1e308 * 1e308'), throwsA(isA<EvaluationError>()));
    });

    test('a bare string is not a value', () {
      expect(() => eval('"H2O" + 1'), throwsA(isA<EvaluationError>()));
    });

    test('dimension errors surface from evaluation', () {
      expect(
        () => eval('m + L', {
          'm': Quantity.exact(1, Dimension.mass),
          'L': Quantity.exact(1, Dimension.length),
        }),
        throwsA(isA<DimensionError>()),
      );
    });
  });

  group('dimension inference without values', () {
    const mass = Dimension.mass;
    const length = Dimension.length;

    test('infers products and quotients', () {
      expect(
        inferDimension(parseExpression('m / L ^ 3'), {'m': mass, 'L': length}),
        mass / length.pow(3),
      );
    });

    test('rejects adding mismatched dimensions', () {
      expect(
        () =>
            inferDimension(parseExpression('m + L'), {'m': mass, 'L': length}),
        throwsA(isA<DimensionError>()),
      );
    });

    test('a constant exponent on a dimensional base is resolved', () {
      expect(
        inferDimension(parseExpression('L ^ (1/2)'), {'L': length}),
        length.pow(0.5),
      );
    });

    test('a variable exponent requires a dimensionless base', () {
      expect(
        () => inferDimension(
          parseExpression('L ^ n'),
          {'L': length, 'n': Dimension.dimensionless},
        ),
        throwsA(isA<DimensionError>()),
      );
    });

    test('sqrt halves, ln requires dimensionless, MW is kg/mol', () {
      expect(inferDimension(parseExpression('sqrt(A)'), {'A': length.pow(2)}),
          length);
      expect(
        () => inferDimension(parseExpression('ln(m)'), {'m': mass}),
        throwsA(isA<DimensionError>()),
      );
      expect(
          inferDimension(parseExpression('MW("H2O")'), {}), molarMassDimension);
    });

    test('does not trip over values that would be zero', () {
      // Evaluating with sample values would divide by zero here;
      // inference never touches values.
      expect(
        inferDimension(
            parseExpression('m / (a - a)'), {'m': mass, 'a': length}),
        mass / length,
      );
    });
  });
}
