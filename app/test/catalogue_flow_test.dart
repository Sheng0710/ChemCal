import 'package:chemcal/app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_services.dart';

Future<void> settle(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('add Colebrook from the catalogue and solve its example', (
    tester,
  ) async {
    final services = memoryServices();
    await tester.pumpWidget(ChemCalApp(services: services));
    await settle(tester);

    await tester.tap(find.byKey(const Key('open-catalogue')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pack-fluids')));
    await tester.pumpAndSettle();
    // Colebrook is below the fold of the pack list; find it as a user would.
    await tester.enterText(
      find.byKey(const Key('catalogue-search')),
      'colebrook',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('entry-fluids.colebrook')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-entry')));
    await settle(tester);

    // Back to the home list.
    for (var i = 0; i < 3; i++) {
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
    await settle(tester);
    await tester.tap(find.text('Colebrook–White friction factor'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('value-eps')), '0.045');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('unit-eps')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('mm').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('value-D')), '0.1');
    await tester.enterText(find.byKey(const Key('value-Re')), '100000');
    await tester.pumpAndSettle();

    expect(find.text('0.0201203'), findsOneWidget);
    expect(find.text('Solved numerically'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(services.database.close);
  });
}
