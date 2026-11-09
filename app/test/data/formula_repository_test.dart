import 'package:chemcal/core/formula_doc.dart';
import 'package:chemcal/data/database.dart';
import 'package:chemcal/data/formula_repository.dart';
import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:flutter_test/flutter_test.dart';

FormulaDoc doc(String id, String name, {String expression = 'y = a * b'}) =>
    FormulaDoc(
      id: id,
      name: name,
      expression: expression,
      variables: const [
        VariableDoc(symbol: 'y', unit: '1'),
        VariableDoc(symbol: 'a', unit: '1'),
        VariableDoc(symbol: 'b', unit: '1'),
      ],
    );

void main() {
  late AppDatabase db;
  late FormulaRepository repo;
  var now = DateTime.utc(2026, 11, 9, 12);

  setUp(() {
    db = AppDatabase.memory();
    repo = FormulaRepository(db, clock: () => now);
  });
  tearDown(() => db.close());

  test('a saved formula can be read back exactly', () async {
    await repo.save(doc('1', 'Product'));
    final entry = await repo.byId('1');
    expect(entry!.doc, doc('1', 'Product'));
    expect(entry.favourite, isFalse);
  });

  test('an invalid formula is refused and nothing is written', () async {
    final broken = doc('2', 'Broken', expression: 'y = a * c');
    await expectLater(repo.save(broken), throwsA(isA<ChemCalError>()));
    expect(await repo.byId('2'), isNull);
  });

  test('updating keeps createdAt and favourite, bumps updatedAt', () async {
    await repo.save(doc('1', 'Product'));
    await repo.setFavourite('1', true);
    now = now.add(const Duration(hours: 1));
    await repo.save(doc('1', 'Product renamed'));
    final entry = await repo.byId('1');
    expect(entry!.doc.name, 'Product renamed');
    expect(entry.favourite, isTrue);
    expect(entry.createdAt, DateTime.utc(2026, 11, 9, 12));
    expect(entry.updatedAt, DateTime.utc(2026, 11, 9, 13));
  });

  test(
    'the list puts favourites first, then sorts by name ignoring case',
    () async {
      await repo.save(doc('1', 'beta'));
      await repo.save(doc('2', 'Alpha'));
      await repo.save(doc('3', 'gamma'));
      await repo.setFavourite('3', true);
      final names = (await repo.watchAll().first)
          .map((e) => e.doc.name)
          .toList();
      expect(names, ['gamma', 'Alpha', 'beta']);
    },
  );

  test('search matches name, category and expression, ignoring case', () async {
    await repo.save(doc('1', 'Reynolds number').copyWith(category: 'Fluids'));
    await repo.save(doc('2', 'Ideal gas', expression: 'y = a * b'));
    expect((await repo.watchAll(query: 'reyn').first).single.doc.id, '1');
    expect((await repo.watchAll(query: 'FLUID').first).single.doc.id, '1');
    expect((await repo.watchAll(query: 'a * b').first).length, 2);
  });

  test('the list stream updates after a change', () async {
    final stream = repo.watchAll();
    expect(await stream.first, isEmpty);
    await repo.save(doc('1', 'Product'));
    expect((await stream.first).length, 1);
  });

  test('delete removes the formula', () async {
    await repo.save(doc('1', 'Product'));
    await repo.delete('1');
    expect(await repo.byId('1'), isNull);
  });
}
