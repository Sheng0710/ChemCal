import 'package:chemcal/app.dart';
import 'package:chemcal/app_scope.dart';
import 'package:chemcal/core/formula_doc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/test_services.dart';

FormulaDoc doc(String id, String name) => FormulaDoc(
  id: id,
  name: name,
  expression: 'y = 2 * x',
  variables: const [
    VariableDoc(symbol: 'y', unit: '1'),
    VariableDoc(symbol: 'x', unit: '1'),
  ],
);

Future<void> settle(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pumpAndSettle();
}

void main() {
  late AppServices services;

  Future<void> start(
    WidgetTester tester, [
    List<FormulaDoc> docs = const [],
  ]) async {
    services = memoryServices();
    await tester.runAsync(() async {
      for (final d in docs) {
        await services.formulas.save(d);
      }
    });
    await tester.pumpWidget(ChemCalApp(services: services));
    await settle(tester);
  }

  Future<void> stop(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(services.database.close);
  }

  testWidgets('empty state invites the first formula', (tester) async {
    await start(tester);
    expect(find.text('No formulas yet'), findsOneWidget);
    expect(find.text('New formula'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('saved formulas are listed with their expression', (
    tester,
  ) async {
    await start(tester, [doc('1', 'Doubling')]);
    expect(find.text('Doubling'), findsOneWidget);
    expect(find.text('y = 2 * x'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('search filters the list', (tester) async {
    await start(tester, [doc('1', 'Alpha'), doc('2', 'Beta')]);
    await tester.enterText(find.byKey(const Key('formula-search')), 'bet');
    await settle(tester);
    expect(find.text('Beta'), findsOneWidget);
    expect(find.text('Alpha'), findsNothing);
    await tester.enterText(find.byKey(const Key('formula-search')), 'zzz');
    await settle(tester);
    expect(find.textContaining('No formulas match'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('starring a formula moves it to the top', (tester) async {
    await start(tester, [doc('1', 'Alpha'), doc('2', 'Beta')]);
    await tester.tap(find.byKey(const Key('favourite-2')));
    await settle(tester);
    final titles = tester
        .widgetList<ListTile>(find.byType(ListTile))
        .map((t) => (t.title! as Text).data)
        .toList();
    expect(titles, ['Beta', 'Alpha']);
    await stop(tester);
  });

  testWidgets('delete asks first, then removes', (tester) async {
    await start(tester, [doc('1', 'Doubling')]);
    await tester.tap(find.byKey(const Key('menu-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete "Doubling"?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await settle(tester);
    expect(find.text('Doubling'), findsNothing);
    await stop(tester);
  });
}
