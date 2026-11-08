import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

void main() {
  test('an engineer computes a pipe Reynolds number in field units', () {
    final f = Formula.parse(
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
    final r = solveFormula(f, 'Re', const {
      'rho': InputValue(998),
      'v': InputValue(2),
      'D': InputValue(50, unit: 'mm'),
      'mu': InputValue(1, unit: 'cP'),
    });
    expect(r.value, closeTo(99800, 1e-6));
  });

  test('the same formula solved backwards for pipe diameter', () {
    final f = Formula.parse(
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
    final r = solveFormula(
      f,
      'D',
      const {
        'Re': InputValue(99800),
        'rho': InputValue(998),
        'v': InputValue(2),
        'mu': InputValue(1, unit: 'cP'),
      },
      outputUnit: 'mm',
    );
    expect(r.value, closeTo(50, 1e-9));
    expect(r.unit.symbol, 'mm');
  });

  test('a stoichiometry calculation with molar mass and uncertainty', () {
    final f = Formula.parse(
      name: 'Grams of sulfuric acid',
      source: 'm = n * MW("H2SO4")',
      variables: const [
        VariableSpec(symbol: 'm', unit: 'g'),
        VariableSpec(symbol: 'n', unit: 'mol'),
      ],
    );
    final r = solveFormula(f, 'm', const {
      'n': InputValue(0.5, uncertainty: 0.001),
    });
    expect(r.value, closeTo(49.036, 1e-3));
    // Dominated by the 0.2% on n.
    expect(r.uncertainty, closeTo(0.0981, 2e-3));
  });

  test('errors carry messages a user can act on', () {
    try {
      Formula.parse(
        name: 'Typo',
        source: 'Re = rho * v * D / muu',
        variables: const [
          VariableSpec(symbol: 'Re', unit: '1'),
          VariableSpec(symbol: 'rho', unit: 'kg/m3'),
          VariableSpec(symbol: 'v', unit: 'm/s'),
          VariableSpec(symbol: 'D', unit: 'm'),
          VariableSpec(symbol: 'mu', unit: 'Pa*s'),
        ],
      );
      fail('should have thrown');
    } on ChemCalError catch (e) {
      expect(e.message, contains('muu'));
    }
  });
}
