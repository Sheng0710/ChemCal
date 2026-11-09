import 'package:chemcal/app.dart';
import 'package:chemcal/app_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/test_services.dart';

Future<void> settle(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pumpAndSettle();
}

void main() {
  late AppServices services;

  Future<void> start(WidgetTester tester) async {
    services = memoryServices();
    await tester.pumpWidget(ChemCalApp(services: services));
    await settle(tester);
  }

  Future<void> stop(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(services.database.close);
  }

  testWidgets('the home screen opens the catalogue with four packs', (
    tester,
  ) async {
    await start(tester);
    await tester.tap(find.byKey(const Key('open-catalogue')));
    await tester.pumpAndSettle();
    expect(find.text('Stoichiometry & solutions'), findsOneWidget);
    expect(find.text('Fluids & transport'), findsOneWidget);
    expect(find.text('Heat, mass transfer & thermo'), findsOneWidget);
    expect(find.text('Reactors & unit operations'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('a pack lists its entries and search filters them', (
    tester,
  ) async {
    await start(tester);
    await tester.tap(find.byKey(const Key('open-catalogue')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pack-fluids')));
    await tester.pumpAndSettle();
    expect(find.text('Reynolds number'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('catalogue-search')),
      'colebrook',
    );
    await tester.pumpAndSettle();
    expect(find.text('Colebrook–White friction factor'), findsOneWidget);
    expect(find.text('Reynolds number'), findsNothing);
    await tester.enterText(
      find.byKey(const Key('catalogue-search')),
      'Re * sqrt',
    );
    await tester.pumpAndSettle();
    expect(find.text('Colebrook–White friction factor'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('an entry shows its validity, source and worked example', (
    tester,
  ) async {
    await start(tester);
    await tester.tap(find.byKey(const Key('open-catalogue')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pack-fluids')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('entry-fluids.reynolds')));
    await tester.pumpAndSettle();
    expect(find.text('Validity'), findsOneWidget);
    expect(find.text('Source'), findsOneWidget);
    expect(find.text('Worked example'), findsOneWidget);
    expect(find.textContaining('turbulent above about 4000'), findsOneWidget);
    expect(find.textContaining('White, Fluid Mechanics'), findsOneWidget);
    expect(find.textContaining('99600.8'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('adding saves a copy once and then shows it is added', (
    tester,
  ) async {
    await start(tester);
    await tester.tap(find.byKey(const Key('open-catalogue')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pack-fluids')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('entry-fluids.reynolds')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-entry')));
    await settle(tester);
    expect(find.text('In my formulas'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byKey(const Key('add-entry'))).onPressed,
      isNull,
    );
    final all = await tester.runAsync(() => services.formulas.watchAll().first);
    expect(all!.single.doc.catalogueId, 'fluids.reynolds');
    await stop(tester);
  });
}
