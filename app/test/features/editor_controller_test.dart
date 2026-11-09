import 'package:chemcal/core/formula_doc.dart';
import 'package:chemcal/features/editor/editor_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a new editor is invalid and says what to do', () {
    final e = EditorController();
    expect(e.isValid, isFalse);
    expect(e.problem, contains('formula'));
    expect(e.isEditing, isFalse);
  });

  test('variables follow the expression in order of appearance', () {
    final e = EditorController()..setExpression('Re = rho * v * D / mu');
    expect(e.variables.map((v) => v.symbol), ['Re', 'rho', 'v', 'D', 'mu']);
    expect(e.variables.every((v) => v.unit == '1'), isTrue);
  });

  test('constants and function names do not become variables', () {
    final e = EditorController()..setExpression('k = A * exp(-Ea / (R * T))');
    expect(e.variables.map((v) => v.symbol), ['k', 'A', 'Ea', 'T']);
  });

  test('a repeated symbol appears once', () {
    final e = EditorController()..setExpression('y = x * x + x');
    expect(e.variables.map((v) => v.symbol), ['y', 'x']);
  });

  test('editing the expression keeps the details of surviving variables', () {
    final e = EditorController()..setExpression('y = a * b');
    e.updateVariable('a', (v) => v.copyWith(unit: 'm', name: 'Length'));
    e.setExpression('y = a * c');
    final a = e.variables.firstWhere((v) => v.symbol == 'a');
    expect(a.unit, 'm');
    expect(a.name, 'Length');
    expect(e.variables.map((v) => v.symbol), ['y', 'a', 'c']);
  });

  test('a half-typed expression leaves the variables alone', () {
    final e = EditorController()..setExpression('y = a * b');
    e.setExpression('y = a * b + "');
    expect(e.variables.map((v) => v.symbol), ['y', 'a', 'b']);
    expect(e.isValid, isFalse);
  });

  test('a dimension mismatch is reported in the engine\'s words', () {
    final e = EditorController()
      ..setName('Reynolds')
      ..setExpression('Re = rho * v * D / mu')
      ..updateVariable('rho', (v) => v.copyWith(unit: 'kg/m3'));
    expect(e.problem, contains('left side'));
  });

  test('a valid formula with no name asks for a name', () {
    final e = EditorController()..setExpression('y = 2 * x');
    expect(e.problem, contains('name'));
    e.setName('Doubling');
    expect(e.isValid, isTrue);
    expect(e.problem, isNull);
  });

  test('build produces a document that round-trips through the engine', () {
    final e = EditorController()
      ..setName('Reynolds')
      ..setCategory('Fluids')
      ..setExpression('Re = rho * v * D / mu')
      ..updateVariable('rho', (v) => v.copyWith(unit: 'kg/m3'))
      ..updateVariable('v', (v) => v.copyWith(unit: 'm/s'))
      ..updateVariable('D', (v) => v.copyWith(unit: 'm'))
      ..updateVariable('mu', (v) => v.copyWith(unit: 'Pa*s'));
    expect(e.isValid, isTrue);
    final doc = e.build();
    expect(doc.category, 'Fluids');
    expect(() => doc.toEngine(), returnsNormally);
  });

  test('building an invalid formula is a programming error', () {
    expect(() => EditorController().build(), throwsStateError);
  });

  test('editing an existing formula keeps its id', () {
    const original = FormulaDoc(
      id: 'keep-me',
      name: 'Doubling',
      expression: 'y = 2 * x',
      variables: [
        VariableDoc(symbol: 'y', unit: 'm'),
        VariableDoc(symbol: 'x', unit: 'm'),
      ],
    );
    final e = EditorController(initial: original);
    expect(e.isEditing, isTrue);
    expect(e.isValid, isTrue);
    e.setName('Doubled');
    expect(e.build().id, 'keep-me');
  });

  test('an existing variable named like a constant is kept', () {
    const original = FormulaDoc(
      id: 'ohm',
      name: 'Ohm',
      expression: 'V = I * R',
      variables: [
        VariableDoc(symbol: 'V', unit: '1'),
        VariableDoc(symbol: 'I', unit: '1'),
        VariableDoc(symbol: 'R', unit: '1'),
      ],
    );
    final e = EditorController(initial: original)
      ..setExpression('V = I * R + 0');
    expect(e.variables.map((v) => v.symbol), ['V', 'I', 'R']);
  });
}
