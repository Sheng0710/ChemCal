// Regression tests for the Plan 2 final review findings.
import 'package:chemcal/app_scope.dart';
import 'package:chemcal/core/formula_doc.dart';
import 'package:chemcal/core/numbers.dart';
import 'package:chemcal/features/calculator/calculator_controller.dart';
import 'package:chemcal/features/calculator/calculator_screen.dart';
import 'package:chemcal/features/editor/editor_controller.dart';
import 'package:chemcal/features/editor/formula_editor_screen.dart';
import 'package:chemcal/features/home/formula_list_screen.dart';
import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:drift/drift.dart' show Value;
import 'package:chemcal/data/database.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_services.dart';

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

Future<void> settle(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('C1: a new controller after editing keeps what the user typed', () {
    test('carryOverFrom copies inputs and the unknown', () {
      final first = CalculatorController(reynolds)
        ..setValueText('rho', '1200')
        ..setValueText('v', '2')
        ..setValueText('D', '0.05')
        ..setValueText('mu', '0.001');
      final second = CalculatorController(reynolds)..carryOverFrom(first);
      expect(second.input('rho').valueText, '1200');
      expect((second.state as CalcResult).result.value, closeTo(120000, 1e-6));
    });

    test('a changed declared unit is not carried over', () {
      final first = CalculatorController(reynolds)
        ..setValueText('D', '50')
        ..setUnit('D', 'mm');
      final edited = reynolds.copyWith(
        variables: [
          for (final v in reynolds.variables)
            v.symbol == 'D' ? v.copyWith(unit: 'in') : v,
        ],
      );
      final second = CalculatorController(edited)..carryOverFrom(first);
      expect(second.input('D').valueText, '');
      expect(second.input('D').unit, 'in');
    });

    testWidgets('edit then save unchanged: fields and result still agree', (
      tester,
    ) async {
      final services = memoryServices();
      await tester.runAsync(() => services.formulas.save(reynolds));
      await tester.pumpWidget(
        AppScope(
          services: services,
          child: const MaterialApp(home: CalculatorScreen(doc: reynolds)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('value-rho')), '1200');
      await tester.enterText(find.byKey(const Key('value-v')), '2');
      await tester.enterText(find.byKey(const Key('value-D')), '0.05');
      await tester.enterText(find.byKey(const Key('value-mu')), '0.001');
      await tester.pumpAndSettle();
      expect(find.text('120000'), findsOneWidget);

      await tester.tap(find.byTooltip('Edit formula'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('editor-save')));
      await settle(tester);

      expect(find.text('120000'), findsOneWidget);
      final rho = tester.widget<TextField>(find.byKey(const Key('value-rho')));
      expect(rho.controller!.text, '1200');
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(services.database.close);
    });
  });

  group('C2: the result unit is separate from the input unit', () {
    test('viewing D in metres does not change the D input unit', () {
      final c = CalculatorController(reynolds)
        ..setValueText('v', '2')
        ..setValueText('D', '50')
        ..setUnit('D', 'mm')
        ..setValueText('mu', '0.001');
      expect((c.state as CalcResult).result.value, closeTo(99800, 1e-6));
      c.setUnknown('D');
      c.setValueText('Re', '99800');
      c.setOutputUnit('D', 'm');
      expect((c.state as CalcResult).result.value, closeTo(0.05, 1e-12));
      c.setUnknown('Re');
      expect(c.input('D').unit, 'mm');
      expect((c.state as CalcResult).result.value, closeTo(99800, 1e-6));
    });

    test('the output unit starts as the declared unit', () {
      final c = CalculatorController(reynolds);
      expect(c.outputUnit('D'), 'm');
    });
  });

  group('C3: a thousands comma is never read as a decimal comma', () {
    test('comma followed by exactly three digits is ambiguous', () {
      for (final s in ['1,000', '12,345', '-1,000', '999,999']) {
        expect(parseUserNumber(s), isNull, reason: s);
        expect(isAmbiguousNumber(s), isTrue, reason: s);
      }
    });

    test('a decimal comma is still accepted', () {
      expect(parseUserNumber('1,5'), 1.5);
      expect(parseUserNumber('0,025'), 0.025);
      expect(parseUserNumber('12,3456'), 12.3456);
      expect(isAmbiguousNumber('1,5'), isFalse);
    });

    test('the calculator says why instead of computing', () {
      final c = CalculatorController(reynolds)
        ..setValueText('rho', '1,000')
        ..setValueText('v', '2')
        ..setValueText('D', '0.05')
        ..setValueText('mu', '0.001');
      expect((c.state as CalcError).message, contains('ambiguous'));
      expect((c.state as CalcError).message, contains('rho'));
    });
  });

  group('I1: uncertainty rounding at every decade', () {
    test('the reported cases', () {
      expect(formatWithUncertainty(1.23456789e8, 1e6), '(1.235 ± 0.010) × 10⁸');
      expect(
        formatWithUncertainty(1.2346e-29, 9.96e-31),
        '(1.23 ± 0.10) × 10⁻²⁹',
      );
    });

    test('mantissas are never 10', () {
      expect(formatValue(1e-18), '1 × 10⁻¹⁸');
      expect(formatValue(1e-9, sigFigs: 15, plain: true), '1e-9');
      expect(formatValue(1e-30, sigFigs: 15, plain: true), '1e-30');
    });

    test(
      'sweep: the uncertainty always shows exactly two significant digits',
      () {
        for (var e = -40; e <= 40; e++) {
          if (e > -8 && e < 8) continue; // fixed notation region
          for (final m in [1.0, 2.5, 9.94, 9.96, 9.999]) {
            final u = m * _pow10(e);
            final v = 1.23456789 * _pow10(e + 3);
            final text = formatWithUncertainty(v, u);
            final match = RegExp(r'\(([-\d.]+) ± ([\d.]+)\)').firstMatch(text);
            expect(match, isNotNull, reason: text);
            final digits = match!
                .group(2)!
                .replaceAll('.', '')
                .replaceFirst(RegExp(r'^0+'), '');
            expect(digits.length, 2, reason: '$v ± $u -> $text');
            final vDecimals =
                match.group(1)!.split('.').elementAtOrNull(1)?.length ?? 0;
            final uDecimals =
                match.group(2)!.split('.').elementAtOrNull(1)?.length ?? 0;
            expect(vDecimals, uDecimals, reason: text);
          }
        }
      },
    );

    test('no negative zero', () {
      expect(formatWithUncertainty(-0.00001, 0.5), '0.00 ± 0.50');
    });
  });

  group('I2: a tiny relative uncertainty is unambiguous', () {
    test('the uncertainty is parenthesised and the value keeps its digits', () {
      expect(formatWithUncertainty(1, 1e-20), '1.00000000000000 ± (1 × 10⁻²⁰)');
    });
  });

  group('I3: formatting never throws for tiny magnitudes', () {
    test('values near the bottom of the double range', () {
      expect(() => formatValue(1e-300, sigFigs: 15), returnsNormally);
      expect(() => formatValue(1e-305), returnsNormally);
      expect(() => formatValue(5e-324), returnsNormally);
      expect(() => formatWithUncertainty(1e-300, 1e-302), returnsNormally);
      expect(() => formatWithUncertainty(1, 5e-324), returnsNormally);
      expect(formatValue(1e-300), '1 × 10⁻³⁰⁰');
    });
  });

  group('I4: a formula needs at least one variable', () {
    test('toEngine refuses a formula with no variables', () {
      const doc = FormulaDoc(
        id: 'k',
        name: 'k',
        expression: 'k_B = R / N_A',
        variables: [],
      );
      expect(() => doc.toEngine(), throwsA(isA<FormulaSyntaxError>()));
    });

    test('the editor explains it', () {
      final e = EditorController()
        ..setName('Boltzmann')
        ..setExpression('k_B = R / N_A');
      expect(e.isValid, isFalse);
      expect(e.problem, contains('variable'));
    });
  });

  group('I5: one corrupt formula does not hide the others', () {
    test('a broken row is listed as broken, the rest still decode', () async {
      final services = memoryServices();
      await services.formulas.save(reynolds);
      await services.database
          .into(services.database.formulas)
          .insert(
            FormulasCompanion.insert(
              id: 'bad',
              name: 'From the future',
              payload: '{"schema":2}',
              createdAt: DateTime.utc(2026),
              updatedAt: DateTime.utc(2026),
            ),
          );
      final entries = await services.formulas.watchAll().first;
      expect(entries, hasLength(2));
      final broken = entries.firstWhere((e) => e.isBroken);
      expect(broken.name, 'From the future');
      expect(broken.problem, contains('newer'));
      expect(
        entries.firstWhere((e) => !e.isBroken).doc.name,
        'Reynolds number',
      );
      await services.database.close();
    });

    testWidgets('the list shows the broken row with a reason', (tester) async {
      final services = memoryServices();
      await tester.runAsync(
        () => services.database
            .into(services.database.formulas)
            .insert(
              FormulasCompanion.insert(
                id: 'bad',
                name: 'Broken one',
                payload: 'not json',
                createdAt: DateTime.utc(2026),
                updatedAt: DateTime.utc(2026),
                category: const Value(''),
              ),
            ),
      );
      await tester.pumpWidget(
        AppScope(
          services: services,
          child: const MaterialApp(home: FormulaListScreen()),
        ),
      );
      await settle(tester);
      expect(find.text('Broken one'), findsOneWidget);
      expect(find.textContaining("Can't open"), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(services.database.close);
    });
  });

  group('I6: the editor remembers a variable that briefly disappears', () {
    test('retyping a symbol restores its unit and default', () {
      final e = EditorController()..setExpression('m = n * M');
      e.updateVariable(
        'M',
        (v) => v.copyWith(unit: 'g/mol', defaultValue: () => 18.015),
      );
      e.setExpression('m = n * ');
      e.setExpression('m = n * M');
      final m = e.variables.firstWhere((v) => v.symbol == 'M');
      expect(m.unit, 'g/mol');
      expect(m.defaultValue, 18.015);
    });
  });

  group('I7: leaving the editor with unsaved changes asks first', () {
    testWidgets('back shows a discard dialog when the draft changed', (
      tester,
    ) async {
      final services = memoryServices();
      await tester.pumpWidget(
        AppScope(
          services: services,
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const FormulaEditorScreen(),
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('editor-name')), 'Draft');
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsOneWidget);
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.text('open'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(services.database.close);
    });

    testWidgets('back leaves at once when nothing changed', (tester) async {
      final services = memoryServices();
      await tester.pumpWidget(
        AppScope(
          services: services,
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const FormulaEditorScreen(),
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsNothing);
      expect(find.text('open'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(services.database.close);
    });
  });

  group('I8: editor default fields are validated', () {
    test('unparseable, ambiguous and negative defaults block saving', () {
      final e = EditorController()
        ..setName('Doubling')
        ..setExpression('y = 2 * x');
      expect(e.isValid, isTrue);
      e.setDefaultValueText('x', '1e');
      expect(e.problem, contains('x'));
      expect(e.fieldError('default-x'), isNotNull);
      e.setDefaultValueText('x', '1,000');
      expect(e.problem, contains('ambiguous'));
      e.setDefaultValueText('x', '3');
      expect(e.isValid, isTrue);
      expect(e.variables.firstWhere((v) => v.symbol == 'x').defaultValue, 3);
      e.setDefaultUncertaintyText('x', '-0.5');
      expect(e.problem, contains('negative'));
      e.setDefaultUncertaintyText('x', '0.5');
      expect(e.isValid, isTrue);
      expect(
        e.variables.firstWhere((v) => v.symbol == 'x').defaultUncertainty,
        0.5,
      );
    });
  });

  group('I9: calculator controls are at least 56 dp', () {
    testWidgets('chip, unit picker and ± button', (tester) async {
      final services = memoryServices();
      await tester.pumpWidget(
        AppScope(
          services: services,
          child: const MaterialApp(home: CalculatorScreen(doc: reynolds)),
        ),
      );
      await tester.pumpAndSettle();
      for (final key in ['chip-D', 'unit-D', 'toggle-uncertainty-D']) {
        expect(
          tester.getSize(find.byKey(Key(key))).height,
          greaterThanOrEqualTo(56),
          reason: key,
        );
      }
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(services.database.close);
    });
  });
}

double _pow10(int e) {
  var r = 1.0;
  for (var i = 0; i < e.abs(); i++) {
    r *= 10;
  }
  return e < 0 ? 1 / r : r;
}

