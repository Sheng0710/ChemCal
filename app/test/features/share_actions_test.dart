import 'package:chemcal/app.dart';
import 'package:chemcal/app_scope.dart';
import 'package:chemcal/core/formula_doc.dart';
import 'package:chemcal/core/share_codec.dart';
import 'package:chemcal/data/database.dart';
import 'package:chemcal/features/share/sharer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeSharer implements Sharer {
  final shared = <FormulaDoc>[];
  String? nextFile;
  @override
  Future<void> shareFormula(FormulaDoc doc) async => shared.add(doc);
  final files = <FormulaDoc>[];
  @override
  Future<void> shareFile(FormulaDoc doc) async => files.add(doc);
  @override
  Future<String?> pickFileText() async => nextFile;
}

const doc = FormulaDoc(
  id: 'd',
  name: 'Doubling',
  expression: 'y = 2 * x',
  variables: [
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
  late FakeSharer sharer;

  Future<void> start(WidgetTester tester) async {
    sharer = FakeSharer();
    services = AppServices(database: AppDatabase.memory(), sharer: sharer);
    await tester.runAsync(() => services.formulas.save(doc));
    await tester.pumpWidget(ChemCalApp(services: services));
    await settle(tester);
  }

  Future<void> stop(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(services.database.close);
  }

  testWidgets('share from the calculator', (tester) async {
    await start(tester);
    await tester.tap(find.text('Doubling'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('share-formula')));
    await settle(tester);
    expect(sharer.shared.single.name, 'Doubling');
    await stop(tester);
  });

  testWidgets('share from the list menu', (tester) async {
    await start(tester);
    await tester.tap(find.byKey(const Key('menu-d')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share link'));
    await settle(tester);
    expect(sharer.shared.single.id, 'd');
    expect(sharer.files, isEmpty);
    await stop(tester);
  });

  testWidgets('send as a file from the list menu', (tester) async {
    await start(tester);
    await tester.tap(find.byKey(const Key('menu-d')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send as file'));
    await settle(tester);
    expect(sharer.files.single.id, 'd');
    expect(sharer.shared, isEmpty);
    await stop(tester);
  });

  testWidgets('import a picked file', (tester) async {
    await start(tester);
    sharer.nextFile = encodeShareFile(
      doc.copyWith(name: 'Tripling', expression: 'y = 3 * x'),
    );
    await tester.tap(find.byKey(const Key('import-file')));
    await settle(tester);
    expect(find.text('Add shared formula?'), findsOneWidget);
    expect(find.text('Tripling'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('a picked file that is not a formula explains why', (
    tester,
  ) async {
    await start(tester);
    sharer.nextFile = 'junk';
    await tester.tap(find.byKey(const Key('import-file')));
    await settle(tester);
    expect(find.textContaining('not a ChemCal formula'), findsOneWidget);
    await stop(tester);
  });
}
