// One part failing must never take the rest of the app down with it: a
// damaged row, a formula that no longer opens, a share that fails.
import 'dart:io';

import 'package:chemcal/app_scope.dart';
import 'package:chemcal/core/formula_doc.dart';
import 'package:chemcal/core/share_codec.dart';
import 'package:chemcal/data/database.dart';
import 'package:chemcal/data/formula_repository.dart';
import 'package:chemcal/data/history_repository.dart';
import 'package:chemcal/features/calculator/calculator_screen.dart';
import 'package:chemcal/features/share/sharer.dart';
import 'package:chemcal/ui/safety.dart';
import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const good = FormulaDoc(
  id: 'good',
  name: 'Doubling',
  expression: 'y = 2 * x',
  variables: [
    VariableDoc(symbol: 'y', unit: 'm'),
    VariableDoc(symbol: 'x', unit: 'm'),
  ],
);

class FailingSharer implements Sharer {
  @override
  Future<void> shareFormula(FormulaDoc doc) async =>
      throw const FileSystemException('disk full');
  @override
  Future<void> shareFile(FormulaDoc doc) async =>
      throw const FileSystemException('disk full');
  @override
  Future<String?> pickFileText() async => null;
}

Future<void> insertRawFormula(AppDatabase db, String id, String payload) => db
    .into(db.formulas)
    .insert(
      FormulasCompanion.insert(
        id: id,
        name: 'Raw $id',
        payload: payload,
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      ),
    );

Future<void> insertRawHistory(
  AppDatabase db, {
  String snapshot = '',
  String inputs = '{}',
  String method = 'isolated',
}) => db
    .into(db.historyEntries)
    .insert(
      HistoryEntriesCompanion.insert(
        formulaId: const Value('good'),
        formulaName: 'Doubling',
        snapshot: snapshot.isEmpty ? good.encode() : snapshot,
        unknown: 'y',
        inputs: inputs,
        resultValue: 2,
        resultUncertainty: 0,
        resultUnit: 'm',
        method: method,
        createdAt: DateTime.utc(2026),
      ),
    );

void main() {
  group('a damaged formula row', () {
    late AppDatabase db;
    late FormulaRepository formulas;
    setUp(() {
      db = AppDatabase.memory();
      formulas = FormulaRepository(db);
    });
    tearDown(() => db.close());

    for (final (label, payload) in [
      ('not JSON', 'garbage'),
      ('a JSON list', '[1, 2]'),
      ('wrong field types', '{"schema": 1, "id": 5, "variables": []}'),
      ('absurd nesting', '{"schema":1,"x":${'[' * 60000}${']' * 60000}}'),
    ]) {
      test('($label) is listed as broken and the rest still load', () async {
        await formulas.save(good);
        await insertRawFormula(db, 'bad', payload);
        final entries = await formulas.watchAll().first;
        expect(entries, hasLength(2));
        expect(entries.firstWhere((e) => e.id == 'bad').isBroken, isTrue);
        expect(entries.firstWhere((e) => e.id == 'good').isBroken, isFalse);
      });
    }
  });

  group('a damaged history row', () {
    late AppDatabase db;
    late HistoryRepository history;
    setUp(() {
      db = AppDatabase.memory();
      history = HistoryRepository(db);
    });
    tearDown(() => db.close());

    for (final (label, insert) in [
      (
        'inputs not a map',
        (AppDatabase d) => insertRawHistory(d, inputs: '[]'),
      ),
      (
        'unknown method',
        (AppDatabase d) => insertRawHistory(d, method: 'magic'),
      ),
      ('bad snapshot', (AppDatabase d) => insertRawHistory(d, snapshot: '{')),
      (
        'bad input value',
        (AppDatabase d) => insertRawHistory(d, inputs: '{"x": {"value": "a"}}'),
      ),
    ]) {
      test('($label) is skipped and the good rows still load', () async {
        await insertRawHistory(db);
        await insert(db);
        final records = await history.watchRecent().first;
        expect(records, hasLength(1));
        expect(await history.byId(2), isNull);
      });
    }
  });

  testWidgets('a formula that no longer opens shows why, not a crash', (
    tester,
  ) async {
    const broken = FormulaDoc(
      id: 'b',
      name: 'Broken',
      expression: 'y = a * b',
      variables: [
        VariableDoc(symbol: 'y', unit: 'kg'),
        VariableDoc(symbol: 'a', unit: 'm'),
        VariableDoc(symbol: 'b', unit: 'm'),
      ],
    );
    final services = AppServices(database: AppDatabase.memory());
    await tester.pumpWidget(
      AppScope(
        services: services,
        child: const MaterialApp(home: CalculatorScreen(doc: broken)),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.textContaining("can't be opened"), findsOneWidget);
    expect(find.textContaining('dimension'), findsOneWidget);
    await services.database.close();
  });

  testWidgets('a failed share tells the user and the screen keeps working', (
    tester,
  ) async {
    final services = AppServices(
      database: AppDatabase.memory(),
      sharer: FailingSharer(),
    );
    await tester.pumpWidget(
      AppScope(
        services: services,
        child: const MaterialApp(home: CalculatorScreen(doc: good)),
      ),
    );
    await tester.tap(find.byKey(const Key('share-formula')));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Could not share'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('value-x')), '3');
    await tester.pump();
    expect(find.byKey(const Key('result-text')), findsOneWidget);
    await services.database.close();
  });

  testWidgets('the failed-widget message renders anywhere, even bare', (
    tester,
  ) async {
    // ErrorWidget.builder may place it outside any MaterialApp, so it must
    // bring its own text direction.
    await tester.pumpWidget(
      friendlyErrorWidget(FlutterErrorDetails(exception: StateError('boom'))),
    );
    expect(tester.takeException(), isNull);
    expect(find.textContaining('went wrong'), findsOneWidget);
  });

  test('the version in shared files matches the app version', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final version = RegExp(
      r'^version:\s*([^+\s]+)',
      multiLine: true,
    ).firstMatch(pubspec)!.group(1);
    expect(appVersion, version);
  });

  test('the engine refuses hostile unit text cleanly', () {
    final registry = UnitRegistry.standard();
    expect(
      () => registry.parse('${'(' * 20000}m${')' * 20000}'),
      throwsA(isA<ChemCalError>()),
    );
  });
}
