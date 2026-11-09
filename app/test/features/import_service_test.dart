import 'package:chemcal/core/formula_doc.dart';
import 'package:chemcal/features/share/import_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/test_services.dart';

FormulaDoc doc(String id, String name, [String expr = 'y = 2 * x']) =>
    FormulaDoc(
      id: id,
      name: name,
      expression: expr,
      variables: const [
        VariableDoc(symbol: 'y', unit: '1'),
        VariableDoc(symbol: 'x', unit: '1'),
      ],
    );

void main() {
  test('a new formula is added with a fresh id', () async {
    final s = memoryServices();
    final added = await ImportService(s.formulas)
        .add(doc('sender', 'Doubling'));
    expect(added.id, isNot('sender'));
    expect((await s.formulas.watchAll().first).single.doc.name, 'Doubling');
    await s.database.close();
  });

  test('a clash is detected by name, ignoring case', () async {
    final s = memoryServices();
    await s.formulas.save(doc('mine', 'Doubling'));
    final service = ImportService(s.formulas);
    expect((await service.clashFor(doc('x', 'DOUBLING')))!.doc.id, 'mine');
    expect(await service.clashFor(doc('x', 'Tripling')), isNull);
    await s.database.close();
  });

  test('keep both saves a numbered copy and leaves mine alone', () async {
    final s = memoryServices();
    await s.formulas.save(doc('mine', 'Doubling'));
    final service = ImportService(s.formulas);
    await service.add(doc('a', 'Doubling', 'y = 3 * x'));
    await service.add(doc('b', 'Doubling', 'y = 4 * x'));
    final names = (await s.formulas.watchAll().first)
        .map((e) => e.doc.name)
        .toList();
    expect(names, ['Doubling', 'Doubling (2)', 'Doubling (3)']);
    expect((await s.formulas.byId('mine'))!.doc.expression, 'y = 2 * x');
    await s.database.close();
  });

  test('replace overwrites mine only when chosen', () async {
    final s = memoryServices();
    await s.formulas.save(doc('mine', 'Doubling'));
    await ImportService(s.formulas)
        .add(doc('a', 'Doubling', 'y = 3 * x'), choice: ClashChoice.replace);
    final all = await s.formulas.watchAll().first;
    expect(all, hasLength(1));
    expect(all.single.doc.id, 'mine');
    expect(all.single.doc.expression, 'y = 3 * x');
    await s.database.close();
  });

  test('rename saves under the new name and requires one', () async {
    final s = memoryServices();
    await s.formulas.save(doc('mine', 'Doubling'));
    final service = ImportService(s.formulas);
    await service.add(
      doc('a', 'Doubling'),
      choice: ClashChoice.rename,
      newName: 'Their doubling',
    );
    expect(
      (await s.formulas.watchAll().first).map((e) => e.doc.name),
      contains('Their doubling'),
    );
    await expectLater(
      service.add(
        doc('b', 'Doubling'),
        choice: ClashChoice.rename,
        newName: '  ',
      ),
      throwsArgumentError,
    );
    await s.database.close();
  });
}
