import 'package:chemcal/app_scope.dart';
import 'package:chemcal/core/formula_doc.dart';
import 'package:chemcal/features/calculator/calculator_screen.dart';
import 'package:chemcal/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/test_services.dart';

const reynolds = FormulaDoc(
  id: 'r',
  name: 'Reynolds number',
  expression: 'Re = rho * v * D / mu',
  variables: [
    VariableDoc(symbol: 'Re', unit: '1'),
    VariableDoc(symbol: 'rho', unit: 'kg/m3', defaultValue: 998),
    VariableDoc(symbol: 'v', unit: 'm/s'),
    VariableDoc(symbol: 'D', unit: 'm'),
    VariableDoc(symbol: 'mu', unit: 'Pa*s'),
  ],
);

void main() {
  late AppServices services;

  Future<void> start(WidgetTester tester) async {
    services = memoryServices();
    await tester.pumpWidget(
      AppScope(
        services: services,
        child: MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: const CalculatorScreen(doc: reynolds),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> stop(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(services.database.close);
  }

  testWidgets('asks for the missing inputs first', (tester) async {
    await start(tester);
    expect(find.textContaining('Enter v, D, mu'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('save-history')))
          .onPressed,
      isNull,
    );
    await stop(tester);
  });

  testWidgets('shows the result as soon as the inputs are complete', (
    tester,
  ) async {
    await start(tester);
    await tester.enterText(find.byKey(const Key('value-v')), '2');
    await tester.enterText(find.byKey(const Key('value-D')), '0.05');
    await tester.enterText(find.byKey(const Key('value-mu')), '0.001');
    await tester.pumpAndSettle();
    expect(find.text('99800'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('shows value ± uncertainty when an input has one', (
    tester,
  ) async {
    await start(tester);
    await tester.enterText(find.byKey(const Key('value-v')), '2');
    await tester.tap(find.byKey(const Key('toggle-uncertainty-v')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('uncertainty-v')), '0.02');
    await tester.enterText(find.byKey(const Key('value-D')), '0.05');
    await tester.enterText(find.byKey(const Key('value-mu')), '0.001');
    await tester.pumpAndSettle();
    expect(find.text('99800 ± 1000'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('tapping a symbol solves for it instead', (tester) async {
    await start(tester);
    await tester.tap(find.byKey(const Key('chip-D')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('value-Re')), '99800');
    await tester.enterText(find.byKey(const Key('value-v')), '2');
    await tester.enterText(find.byKey(const Key('value-mu')), '0.001');
    await tester.pumpAndSettle();
    expect(find.text('D ='), findsOneWidget);
    expect(find.text('0.05'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('an engine error is shown in words', (tester) async {
    await start(tester);
    await tester.enterText(find.byKey(const Key('value-v')), '2');
    await tester.enterText(find.byKey(const Key('value-D')), '0.05');
    await tester.enterText(find.byKey(const Key('value-mu')), '0');
    await tester.pumpAndSettle();
    expect(find.textContaining('division by zero'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('saving records the calculation in history', (tester) async {
    await start(tester);
    await tester.enterText(find.byKey(const Key('value-v')), '2');
    await tester.enterText(find.byKey(const Key('value-D')), '0.05');
    await tester.enterText(find.byKey(const Key('value-mu')), '0.001');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('save-history')));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Saved to history'), findsOneWidget);
    final records = await tester.runAsync(
      () => services.history.watchRecent().first,
    );
    expect(records!.single.value, closeTo(99800, 1e-6));
    await stop(tester);
  });

  testWidgets('a caveat from the engine is shown under the result', (
    tester,
  ) async {
    services = memoryServices();
    const square = FormulaDoc(
      id: 's',
      name: 'Square',
      expression: 'x = (y - 10)^2',
      variables: [
        VariableDoc(symbol: 'y', unit: '1'),
        VariableDoc(symbol: 'x', unit: '1'),
      ],
    );
    await tester.pumpWidget(
      AppScope(
        services: services,
        child: const MaterialApp(home: CalculatorScreen(doc: square)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('value-x')), '4');
    await tester.pumpAndSettle();
    expect(find.text('12'), findsOneWidget);
    expect(find.textContaining('another solution'), findsOneWidget);
    await stop(tester);
  });
}
