import 'package:chemcal/app_scope.dart';
import 'package:chemcal/core/formula_doc.dart';
import 'package:chemcal/features/editor/formula_editor_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/test_services.dart';

void main() {
  late AppServices services;

  Future<void> start(WidgetTester tester, {FormulaDoc? initial}) async {
    services = memoryServices();
    await tester.pumpWidget(
      AppScope(
        services: services,
        child: MaterialApp(home: FormulaEditorScreen(initial: initial)),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> stop(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(services.database.close);
  }

  Future<void> type(WidgetTester tester, String key, String text) async {
    final finder = find.byKey(Key(key));
    await tester.ensureVisible(finder);
    await tester.enterText(finder, text);
    await tester.pumpAndSettle();
  }

  String status(WidgetTester tester) => tester
      .widget<Text>(
        find.descendant(
          of: find.byKey(const Key('editor-status')),
          matching: find.byType(Text),
        ),
      )
      .data!;

  testWidgets('typing an expression creates a row per variable', (
    tester,
  ) async {
    await start(tester);
    await type(tester, 'editor-expression', 'Re = rho * v * D / mu');
    for (final s in ['Re', 'rho', 'v', 'D', 'mu']) {
      expect(find.byKey(Key('var-unit-$s')), findsOneWidget, reason: s);
    }
    await stop(tester);
  });

  testWidgets('status explains the problem until the formula is valid', (
    tester,
  ) async {
    await start(tester);
    await type(tester, 'editor-name', 'Reynolds');
    await type(tester, 'editor-expression', 'Re = rho * v * D / mu');
    expect(status(tester), 'Ready to save');
    await type(tester, 'var-unit-rho', 'kg/m3');
    expect(status(tester), contains('left side'));
    await type(tester, 'var-unit-v', 'm/s');
    await type(tester, 'var-unit-D', 'm');
    await type(tester, 'var-unit-mu', 'Pa*s');
    expect(status(tester), 'Ready to save');
    await stop(tester);
  });

  testWidgets('an unknown unit is flagged on its field', (tester) async {
    await start(tester);
    await type(tester, 'editor-expression', 'y = 2 * x');
    await type(tester, 'var-unit-x', 'flurbs');
    expect(find.text('Unknown unit'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('save is disabled until valid, then stores the formula', (
    tester,
  ) async {
    await start(tester);
    final save = find.byKey(const Key('editor-save'));
    expect(tester.widget<IconButton>(save).onPressed, isNull);
    await type(tester, 'editor-name', 'Doubling');
    await type(tester, 'editor-expression', 'y = 2 * x');
    await tester.tap(save);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    final all = await tester.runAsync(() => services.formulas.watchAll().first);
    expect(all!.single.doc.name, 'Doubling');
    await stop(tester);
  });

  testWidgets('the keypad inserts at the cursor', (tester) async {
    await start(tester);
    await type(tester, 'editor-expression', 'y = x');
    await tester.tap(find.widgetWithText(ActionChip, 'sqrt('));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(
      find.byKey(const Key('editor-expression')),
    );
    expect(field.controller!.text, 'y = xsqrt(');
    await stop(tester);
  });

  testWidgets('editing shows the existing formula', (tester) async {
    await start(
      tester,
      initial: const FormulaDoc(
        id: 'f',
        name: 'Doubling',
        expression: 'y = 2 * x',
        variables: [
          VariableDoc(symbol: 'y', unit: 'm'),
          VariableDoc(symbol: 'x', unit: 'm'),
        ],
      ),
    );
    expect(find.text('Edit formula'), findsOneWidget);
    expect(find.text('Doubling'), findsOneWidget);
    expect(status(tester), 'Ready to save');
    await stop(tester);
  });
}
