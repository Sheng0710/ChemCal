import 'package:chemcal/app.dart';
import 'package:chemcal/app_scope.dart';
import 'package:chemcal/data/database.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('on a real device: write, run and save a formula', (tester) async {
    // A fresh on-disk database through the same path the app uses.
    final name = 'chemcal_it_${DateTime.now().microsecondsSinceEpoch}';
    final services = AppServices(database: AppDatabase(driftDatabase(name: name)));
    await tester.pumpWidget(ChemCalApp(services: services));
    await tester.pumpAndSettle();

    await tester.tap(find.text('New formula'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('editor-name')), 'Molar mass check');
    await tester.enterText(find.byKey(const Key('editor-expression')), 'm = n * MW("H2SO4")');
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('var-unit-m')), 'g');
    await tester.enterText(find.byKey(const Key('var-unit-n')), 'mol');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('editor-save')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Molar mass check'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('value-n')), '0.5');
    await tester.pumpAndSettle();
    expect(find.textContaining('49.03'), findsOneWidget);

    await tester.tap(find.byKey(const Key('save-history')));
    await tester.pumpAndSettle();
    expect(find.text('Saved to history'), findsOneWidget);
    await services.database.close();
  });
}
