import 'package:chemcal/core/formula_doc.dart';
import 'package:chemcal/data/database.dart';
import 'package:chemcal/data/formula_repository.dart';
import 'package:chemcal/data/history_repository.dart';
import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:flutter_test/flutter_test.dart';

const doubling = FormulaDoc(
  id: 'f1',
  name: 'Doubling',
  expression: 'y = 2 * x',
  variables: [
    VariableDoc(symbol: 'y', unit: 'm'),
    VariableDoc(symbol: 'x', unit: 'm'),
  ],
);

void main() {
  late AppDatabase db;
  late HistoryRepository history;
  late FormulaRepository formulas;
  var now = DateTime.utc(2026, 11, 9, 12);

  setUp(() {
    db = AppDatabase.memory();
    history = HistoryRepository(db, clock: () => now);
    formulas = FormulaRepository(db, clock: () => now);
  });
  tearDown(() => db.close());

  Future<int> run(FormulaDoc doc, double x) {
    const inputs = <String, InputValue>{};
    final withX = {...inputs, 'x': InputValue(x, uncertainty: 0.1, unit: 'cm')};
    final result = solveFormula(doc.toEngine(), 'y', withX);
    return history.record(
      formula: doc,
      unknown: 'y',
      inputs: withX,
      result: result,
    );
  }

  test('a record keeps inputs, units, result and method', () async {
    final id = await run(doubling, 3);
    final r = (await history.byId(id))!;
    expect(r.formulaName, 'Doubling');
    expect(r.unknown, 'y');
    expect(r.inputs['x']!.value, 3);
    expect(r.inputs['x']!.uncertainty, 0.1);
    expect(r.inputs['x']!.unit, 'cm');
    expect(r.value, closeTo(0.06, 1e-12));
    expect(r.uncertainty, closeTo(0.002, 1e-12));
    expect(r.unit, 'm');
    expect(r.method, SolveMethod.isolated);
    expect(r.createdAt, now);
  });

  test('editing the formula afterwards does not change the record', () async {
    await formulas.save(doubling);
    final id = await run(doubling, 3);
    await formulas.save(
      doubling.copyWith(name: 'Tripling', expression: 'y = 3 * x'),
    );
    final r = (await history.byId(id))!;
    expect(r.snapshot.expression, 'y = 2 * x');
    expect(r.formulaName, 'Doubling');
  });

  test('deleting the formula leaves the record readable', () async {
    await formulas.save(doubling);
    final id = await run(doubling, 3);
    await formulas.delete('f1');
    final r = (await history.byId(id))!;
    expect(r.snapshot, doubling);
    expect(r.value, closeTo(0.06, 1e-12));
  });

  test('recent records come newest first', () async {
    await run(doubling, 1);
    now = now.add(const Duration(minutes: 1));
    await run(doubling, 2);
    final list = await history.watchRecent().first;
    expect(list.map((r) => r.inputs['x']!.value), [2, 1]);
  });

  test('delete and clear', () async {
    final a = await run(doubling, 1);
    await run(doubling, 2);
    await history.delete(a);
    expect((await history.watchRecent().first).length, 1);
    await history.clear();
    expect(await history.watchRecent().first, isEmpty);
  });

  test('input JSON round-trips, including a missing unit', () {
    const v = InputValue(1.5, uncertainty: 0.01);
    final back = inputValueFromJson(inputValueToJson(v));
    expect(back.value, 1.5);
    expect(back.uncertainty, 0.01);
    expect(back.unit, isNull);
  });
}
