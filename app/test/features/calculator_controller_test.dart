import 'package:chemcal/core/formula_doc.dart';
import 'package:chemcal/features/calculator/calculator_controller.dart';
import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:flutter_test/flutter_test.dart';

const reynolds = FormulaDoc(
  id: 'r',
  name: 'Reynolds number',
  expression: 'Re = rho * v * D / mu',
  variables: [
    VariableDoc(symbol: 'Re', unit: '1'),
    VariableDoc(symbol: 'rho', unit: 'kg/m3', defaultValue: 998),
    VariableDoc(symbol: 'v', unit: 'm/s'),
    VariableDoc(symbol: 'D', unit: 'm'),
    VariableDoc(symbol: 'mu', unit: 'Pa*s'),
  ],
);

void main() {
  late CalculatorController c;
  setUp(() => c = CalculatorController(reynolds));

  test('starts solving for the first variable with defaults filled in', () {
    expect(c.unknown, 'Re');
    expect(c.input('rho').valueText, '998');
    expect(c.state, isA<CalcIncomplete>());
    expect((c.state as CalcIncomplete).missing, ['v', 'D', 'mu']);
  });

  test('computes once every input has a value', () {
    c.setValueText('v', '2');
    c.setValueText('D', '50');
    c.setUnit('D', 'mm');
    c.setValueText('mu', '1');
    c.setUnit('mu', 'cP');
    final state = c.state as CalcResult;
    expect(state.result.value, closeTo(99800, 1e-6));
  });

  test('half-typed numbers are incomplete, never an error', () {
    c.setValueText('v', '2');
    c.setValueText('D', '0.05');
    for (final partial in ['-', '.', '1e', '1e-']) {
      c.setValueText('mu', partial);
      expect(c.state, isA<CalcIncomplete>(), reason: partial);
    }
  });

  test('uncertainties propagate to the result', () {
    c.setValueText('v', '2');
    c.setUncertaintyText('v', '0.02');
    c.setValueText('D', '0.05');
    c.setValueText('mu', '0.001');
    final r = (c.state as CalcResult).result;
    expect(r.uncertainty / r.value, closeTo(0.01, 1e-9));
  });

  test('a negative uncertainty is an error naming the variable', () {
    c.setValueText('v', '2');
    c.setUncertaintyText('v', '-1');
    c.setValueText('D', '0.05');
    c.setValueText('mu', '0.001');
    expect((c.state as CalcError).message, contains('v'));
  });

  test('switching the unknown solves for another variable', () {
    c.setUnknown('D');
    c.setValueText('Re', '99800');
    c.setValueText('v', '2');
    c.setValueText('mu', '0.001');
    final r = (c.state as CalcResult).result;
    expect(r.unknown, 'D');
    expect(r.value, closeTo(0.05, 1e-12));
  });

  test("the result is shown in the unknown's output unit", () {
    c.setUnknown('D');
    c.setOutputUnit('D', 'mm');
    c.setValueText('Re', '99800');
    c.setValueText('v', '2');
    c.setValueText('mu', '0.001');
    expect((c.state as CalcResult).result.value, closeTo(50, 1e-9));
  });

  test('an engine error surfaces as a readable message', () {
    c.setValueText('v', '2');
    c.setValueText('D', '0.05');
    c.setValueText('mu', '0');
    expect((c.state as CalcError).message, contains('zero'));
  });

  test('listeners are notified on every change', () {
    var calls = 0;
    c.addListener(() => calls++);
    c.setValueText('v', '2');
    c.setUnit('D', 'mm');
    c.setUnknown('mu');
    expect(calls, 3);
  });

  test('lastInputs carries what produced the current result', () {
    c.setValueText('v', '2');
    c.setValueText('D', '0.05');
    c.setValueText('mu', '0.001');
    expect(c.lastInputs.keys, containsAll(['rho', 'v', 'D', 'mu']));
    expect(c.lastInputs['v'], isA<InputValue>());
  });

  test('unit choices come from the declared unit', () {
    expect(c.unitChoices('D'), containsAll(['m', 'mm', 'in']));
  });
}
