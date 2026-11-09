import 'package:chemcal_catalogue/chemcal_catalogue.dart';
import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

const doubling = CatalogueEntry(
  id: 'test.doubling',
  version: 1,
  pack: 'test',
  name: 'Doubling',
  category: 'Test',
  description: '',
  expression: 'y = 2 * x',
  variables: [
    CatalogueVariable(symbol: 'y', name: 'Result', unit: 'm'),
    CatalogueVariable(symbol: 'x', name: 'Input', unit: 'm', defaultValue: 1),
  ],
  citation: 'Arithmetic',
  validity: 'Always.',
  example: WorkedExample(
    unknown: 'y',
    inputs: {'x': ExampleInput(21, 'cm')},
    expected: 42,
    unit: 'cm',
    relativeTolerance: 1e-12,
  ),
);

void main() {
  test('an entry becomes an engine formula with its variables and defaults', () {
    final formula = doubling.toFormula();
    expect(formula.symbols, ['y', 'x']);
    expect(formula.variable('x').defaultValue, 1);
    expect(formula.variable('x').name, 'Input');
  });

  test('solveExample solves the worked example in its own units', () {
    final r = doubling.solveExample();
    expect(r.value, closeTo(42, 1e-12));
    expect(r.unit.symbol, 'cm');
  });

  test('an invalid entry surfaces the engine error', () {
    const broken = CatalogueEntry(
      id: 'test.broken',
      version: 1,
      pack: 'test',
      name: 'Broken',
      category: 'Test',
      description: '',
      expression: 'y = 2 * z',
      variables: [CatalogueVariable(symbol: 'y', name: '', unit: '1')],
      citation: 'x',
      validity: 'x',
      example: WorkedExample(
          unknown: 'y', inputs: {}, expected: 0, unit: '1', relativeTolerance: 0),
    );
    expect(() => broken.toFormula(), throwsA(isA<ChemCalError>()));
  });
}
