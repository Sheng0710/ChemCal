import 'package:chemcal/app_scope.dart';
import 'package:chemcal/core/formula_doc.dart';
import 'package:chemcal/core/share_codec.dart';
import 'package:chemcal/features/share/import_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/test_services.dart';

const incoming = FormulaDoc(
  id: 'sender',
  name: 'Doubling',
  category: 'Test',
  expression: 'y = 2 * x',
  variables: [
    VariableDoc(symbol: 'y', name: 'Result', unit: 'm'),
    VariableDoc(symbol: 'x', unit: 'm'),
  ],
);
final shared = SharedFormula(
  doc: incoming,
  exportedAt: DateTime.utc(2026, 11, 9),
  appVersion: '1.0.0',
);

/// Gives database work real time to finish. A save that first checks for a
/// name clash and then finds a free name makes several round trips, so one
/// short window is not enough.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
  }
}

void main() {
  late AppServices services;
  Future<void> start(WidgetTester tester, Widget screen) async {
    services = memoryServices();
    await tester.pumpWidget(
      AppScope(
        services: services,
        child: MaterialApp(home: screen),
      ),
    );
    await settle(tester);
  }

  Future<void> stop(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(services.database.close);
  }

  testWidgets('shows what will be added before anything is saved', (
    tester,
  ) async {
    await start(tester, ImportScreen(shared: shared));
    expect(find.text('Add shared formula?'), findsOneWidget);
    expect(find.text('Doubling'), findsOneWidget);
    expect(find.text('y = 2 * x'), findsOneWidget);
    expect(find.textContaining('Result'), findsOneWidget);
    expect(
      await tester.runAsync(() => services.formulas.watchAll().first),
      isEmpty,
    );
    await stop(tester);
  });

  testWidgets('Add saves it under a new id', (tester) async {
    await start(tester, ImportScreen(shared: shared));
    await tester.tap(find.byKey(const Key('import-add')));
    await settle(tester);
    final all = await tester.runAsync(() => services.formulas.watchAll().first);
    expect(all!.single.doc.name, 'Doubling');
    expect(all.single.doc.id, isNot('sender'));
    await stop(tester);
  });

  testWidgets('Discard saves nothing', (tester) async {
    await start(tester, ImportScreen(shared: shared));
    await tester.tap(find.byKey(const Key('import-discard')));
    await settle(tester);
    expect(
      await tester.runAsync(() => services.formulas.watchAll().first),
      isEmpty,
    );
    await stop(tester);
  });

  testWidgets('a name clash offers the choices and defaults to keep both', (
    tester,
  ) async {
    services = memoryServices();
    await tester.runAsync(
      () => services.formulas.save(
        incoming.copyWith(id: 'mine', expression: 'y = 3 * x'),
      ),
    );
    await tester.pumpWidget(
      AppScope(
        services: services,
        child: MaterialApp(home: ImportScreen(shared: shared)),
      ),
    );
    await settle(tester);
    expect(find.textContaining('already have'), findsOneWidget);
    expect(find.byKey(const Key('clash-keepBoth')), findsOneWidget);
    expect(find.byKey(const Key('clash-replace')), findsOneWidget);
    expect(find.byKey(const Key('clash-rename')), findsOneWidget);
    await tester.tap(find.byKey(const Key('import-add')));
    await settle(tester);
    final names = (await tester.runAsync(
      () => services.formulas.watchAll().first,
    ))!.map((e) => e.doc.name);
    expect(names, containsAll(['Doubling', 'Doubling (2)']));
    await stop(tester);
  });

  testWidgets('rename needs a name before Add is enabled', (tester) async {
    services = memoryServices();
    await tester.runAsync(
      () => services.formulas.save(incoming.copyWith(id: 'mine')),
    );
    await tester.pumpWidget(
      AppScope(
        services: services,
        child: MaterialApp(home: ImportScreen(shared: shared)),
      ),
    );
    await settle(tester);
    await tester.tap(find.byKey(const Key('clash-rename')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('import-add')))
          .onPressed,
      isNull,
    );
    await tester.enterText(
      find.byKey(const Key('import-rename-field')),
      'Their doubling',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('import-add')));
    await settle(tester);
    final names = (await tester.runAsync(
      () => services.formulas.watchAll().first,
    ))!.map((e) => e.doc.name);
    expect(names, contains('Their doubling'));
    await stop(tester);
  });

  testWidgets('an error page explains and offers only Close', (tester) async {
    await start(
      tester,
      const ImportScreen.error('This is not a ChemCal formula file or link.'),
    );
    expect(find.byKey(const Key('import-error')), findsOneWidget);
    expect(find.textContaining('not a ChemCal formula'), findsOneWidget);
    expect(find.byKey(const Key('import-add')), findsNothing);
    await stop(tester);
  });

  testWidgets('defaults are shown as people write them', (tester) async {
    final withDefault = SharedFormula(
      doc: incoming.copyWith(
        variables: const [
          VariableDoc(symbol: 'y', unit: 'm'),
          VariableDoc(symbol: 'x', unit: 'm', defaultValue: 998),
        ],
      ),
      exportedAt: DateTime.utc(2026, 11, 9),
      appVersion: '1.0.0',
    );
    await start(tester, ImportScreen(shared: withDefault));
    expect(find.textContaining('default 998'), findsOneWidget);
    expect(find.textContaining('998.0'), findsNothing);
    await stop(tester);
  });
}
