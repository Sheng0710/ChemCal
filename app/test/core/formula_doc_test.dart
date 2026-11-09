import 'package:chemcal/core/formula_doc.dart';
import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:flutter_test/flutter_test.dart';

FormulaDoc reynolds() => const FormulaDoc(
  id: 'abc',
  name: 'Reynolds number',
  category: 'Fluids',
  expression: 'Re = rho * v * D / mu',
  variables: [
    VariableDoc(symbol: 'Re', unit: '1'),
    VariableDoc(
      symbol: 'rho',
      name: 'Density',
      unit: 'kg/m3',
      defaultValue: 998,
    ),
    VariableDoc(symbol: 'v', unit: 'm/s', defaultUncertainty: 0.02),
    VariableDoc(symbol: 'D', unit: 'm'),
    VariableDoc(symbol: 'mu', unit: 'Pa*s'),
  ],
);

void main() {
  test('JSON round-trip is lossless', () {
    final doc = reynolds();
    expect(FormulaDoc.decode(doc.encode()), doc);
  });

  test('JSON carries the schema version', () {
    expect(reynolds().toJson()['schema'], 1);
  });

  test('catalogue provenance survives the round-trip', () {
    final doc = reynolds().copyWith(
      catalogueId: 'fluids.reynolds',
      catalogueVersion: 2,
    );
    final back = FormulaDoc.decode(doc.encode());
    expect(back.catalogueId, 'fluids.reynolds');
    expect(back.catalogueVersion, 2);
  });

  test('a document from a newer app version is refused clearly', () {
    final json = reynolds().toJson()..['schema'] = 99;
    expect(
      () => FormulaDoc.fromJson(json),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('newer'),
        ),
      ),
    );
  });

  test('a missing or mistyped field is named', () {
    final json = reynolds().toJson()..remove('expression');
    expect(
      () => FormulaDoc.fromJson(json),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('expression'),
        ),
      ),
    );
    final bad = reynolds().toJson()..['variables'] = 'nope';
    expect(() => FormulaDoc.fromJson(bad), throwsA(isA<FormatException>()));
  });

  test('converts to a working engine formula', () {
    final formula = reynolds().toEngine();
    final r = solveFormula(formula, 'Re', const {
      'rho': InputValue(998),
      'v': InputValue(2),
      'D': InputValue(0.05),
      'mu': InputValue(0.001),
    });
    expect(r.value, closeTo(99800, 1e-6));
  });

  test('an invalid document surfaces the engine error', () {
    final broken = reynolds().copyWith(expression: 'Re = rho * v * D');
    expect(() => broken.toEngine(), throwsA(isA<ChemCalError>()));
  });

  test('newId is 32 hex characters and unique', () {
    final ids = {for (var i = 0; i < 1000; i++) newId()};
    expect(ids.length, 1000);
    expect(ids.first, matches(RegExp(r'^[0-9a-f]{32}$')));
  });
}
