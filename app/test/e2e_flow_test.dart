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
  testWidgets('write a formula, run it, save the result', (tester) async {
    final services = memoryServices();
    await tester.pumpWidget(ChemCalApp(services: services));
    await settle(tester);

    await tester.tap(find.text('New formula'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('editor-name')), 'Doubling');
    await tester.enterText(
      find.byKey(const Key('editor-expression')),
      'y = 2 * x',
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('var-unit-y')), 'm');
    await tester.enterText(find.byKey(const Key('var-unit-x')), 'm');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('editor-save')));
    await settle(tester);

    expect(find.text('Doubling'), findsOneWidget);
    await tester.tap(find.text('Doubling'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('value-x')), '21');
    await tester.pumpAndSettle();
    expect(find.text('42'), findsOneWidget);

    await tester.tap(find.byKey(const Key('save-history')));
    await settle(tester);
    expect(find.text('Saved to history'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(services.database.close);
  });
}
