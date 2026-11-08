import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

void main() {
  Formula reynolds() => Formula.parse(
        name: 'Reynolds number',
        source: 'Re = rho * v * D / mu',
        variables: const [
          VariableSpec(symbol: 'Re', unit: '1'),
          VariableSpec(symbol: 'rho', name: 'Density', unit: 'kg/m3'),
          VariableSpec(symbol: 'v', name: 'Velocity', unit: 'm/s'),
          VariableSpec(symbol: 'D', name: 'Diameter', unit: 'm'),
          VariableSpec(symbol: 'mu', name: 'Viscosity', unit: 'Pa*s'),
        ],
      );

  test('a valid formula parses and exposes its parts', () {
    final f = reynolds();
    expect(f.name, 'Reynolds number');
    expect(f.symbols, ['Re', 'rho', 'v', 'D', 'mu']);
    expect(f.variable('rho').name, 'Density');
  });

  test('a constant need not be declared', () {
    expect(
      () => Formula.parse(
        name: 'Ideal gas',
        source: 'P * V = n * R * T',
        variables: const [
          VariableSpec(symbol: 'P', unit: 'Pa'),
          VariableSpec(symbol: 'V', unit: 'm3'),
          VariableSpec(symbol: 'n', unit: 'mol'),
          VariableSpec(symbol: 'T', unit: 'K'),
        ],
      ),
      returnsNormally,
    );
  });

  test('an undeclared variable is named', () {
    expect(
      () => Formula.parse(
        name: 'x',
        source: 'y = a + b',
        variables: const [
          VariableSpec(symbol: 'y', unit: '1'),
          VariableSpec(symbol: 'a', unit: '1'),
        ],
      ),
      throwsA(isA<FormulaSyntaxError>()
          .having((e) => e.message, 'message', contains('"b"'))),
    );
  });

  test('an unused declared variable is named, since it is usually a typo', () {
    expect(
      () => Formula.parse(
        name: 'x',
        source: 'y = a',
        variables: const [
          VariableSpec(symbol: 'y', unit: '1'),
          VariableSpec(symbol: 'a', unit: '1'),
          VariableSpec(symbol: 'aa', unit: '1'),
        ],
      ),
      throwsA(isA<FormulaSyntaxError>()
          .having((e) => e.message, 'message', contains('"aa"'))),
    );
  });

  test('a duplicate symbol is refused', () {
    expect(
      () => Formula.parse(
        name: 'x',
        source: 'y = a',
        variables: const [
          VariableSpec(symbol: 'y', unit: '1'),
          VariableSpec(symbol: 'a', unit: '1'),
          VariableSpec(symbol: 'a', unit: 'm'),
        ],
      ),
      throwsA(isA<FormulaSyntaxError>()),
    );
  });

  test('an unknown unit is named', () {
    expect(
      () => Formula.parse(
        name: 'x',
        source: 'y = a',
        variables: const [
          VariableSpec(symbol: 'y', unit: 'flurbs'),
          VariableSpec(symbol: 'a', unit: 'flurbs'),
        ],
      ),
      throwsA(isA<UnitError>()),
    );
  });

  test('mismatched sides are refused when the formula is written', () {
    expect(
      () => Formula.parse(
        name: 'Wrong Reynolds',
        source: 'Re = rho * v * D',
        variables: const [
          VariableSpec(symbol: 'Re', unit: '1'),
          VariableSpec(symbol: 'rho', unit: 'kg/m3'),
          VariableSpec(symbol: 'v', unit: 'm/s'),
          VariableSpec(symbol: 'D', unit: 'm'),
        ],
      ),
      throwsA(isA<DimensionError>()
          .having((e) => e.message, 'message', contains('left'))),
    );
  });

  test('an affine unit is accepted for a variable', () {
    // Variables may be entered in degC; conversion happens on entry.
    expect(
      () => Formula.parse(
        name: 'T',
        source: 'T2 = T1 + dT',
        variables: const [
          VariableSpec(symbol: 'T2', unit: '°C'),
          VariableSpec(symbol: 'T1', unit: '°C'),
          VariableSpec(symbol: 'dT', unit: 'Δ°C'),
        ],
      ),
      returnsNormally,
    );
  });
}
