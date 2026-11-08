# ChemCal App Plan — Part 2 (Controllers, Screens, Device)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans. Continues `2026-11-09-chemcal-app.md`; its Global Constraints and Review Focus apply to every task here.

**Spec:** `docs/superpowers/specs/2026-11-09-chemcal-design.md`

Covers Tasks 6–11: unit choices and the calculator controller, the editor controller, theme and home screen, the calculator screen, the editor screen, and an end-to-end run on a real Android emulator.

**Widget tests and Drift:** Drift streams do real asynchronous work that `testWidgets`' fake clock does not advance. Every database write or read inside a widget test runs in `tester.runAsync(...)`, followed by `await tester.pumpAndSettle()`. Each test closes its database inside `runAsync` after unmounting the tree with `await tester.pumpWidget(const SizedBox())`.

---

## Task 6: Unit choices and calculator controller

**Files:**
- Create: `app/lib/core/unit_choices.dart`
- Create: `app/lib/features/calculator/calculator_controller.dart`
- Test: `app/test/core/unit_choices_test.dart`
- Test: `app/test/features/calculator_controller_test.dart`

**Interfaces:**
- Consumes: `FormulaDoc`, `parseUserNumber`, `formatValue`, engine `solveFormula`, `UnitRegistry`, `ChemCalError`
- Produces:
  - `List<String> unitChoicesFor(String declared, UnitRegistry registry)` — the declared unit first, then common units of the same dimension, then the registry's own; absolute-temperature variables never offer delta units and delta variables never offer affine units; dimensionless variables offer only `1` (or `deg`/`rad` when declared as an angle)
  - `sealed class CalcState`: `CalcIncomplete(List<String> missing)`, `CalcError(String message)`, `CalcResult(SolveResult result)`
  - `class VariableInput` with mutable `valueText`, `uncertaintyText`, `unit`
  - `class CalculatorController extends ChangeNotifier`: `CalculatorController(FormulaDoc doc, {UnitRegistry? registry})`; `doc`, `registry`; `String get unknown`; `void setUnknown(String)`; `VariableInput input(String)`; `void setValueText(String symbol, String text)`; `void setUncertaintyText(String symbol, String text)`; `void setUnit(String symbol, String unit)`; `List<String> unitChoices(String symbol)`; `CalcState get state`; `Map<String, InputValue> get lastInputs`
- The unknown starts as the first declared variable. Its row's unit is the output unit. A number already typed in the unknown's row is passed to the solver as the starting guess.

**This task owns Review Focus 2 and 5.**

- [ ] **Step 1: Write the failing tests**

`app/test/core/unit_choices_test.dart`:
```dart
import 'package:chemcal/core/unit_choices.dart';
import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final registry = UnitRegistry.standard();
  List<String> choices(String declared) => unitChoicesFor(declared, registry);

  test('the declared unit comes first, even when not in the common list', () {
    expect(choices('kJ/(kg*K)').first, 'kJ/(kg*K)');
  });

  test('pressure offers the units engineers use', () {
    expect(choices('Pa'), containsAll(['Pa', 'kPa', 'MPa', 'bar', 'atm', 'psi']));
  });

  test('every choice has the declared dimension', () {
    final base = registry.parse('kg/m3').dimension;
    for (final c in choices('kg/m3')) {
      expect(registry.parse(c).dimension, base, reason: c);
    }
  });

  test('choices are unique', () {
    final list = choices('m');
    expect(list.toSet().length, list.length);
  });

  test('an absolute temperature never offers a difference unit', () {
    final list = choices('K');
    expect(list, containsAll(['K', '°C', '°F']));
    expect(list.where((c) => c.contains('Δ')), isEmpty);
  });

  test('a temperature difference never offers an absolute affine unit', () {
    final list = choices('Δ°C');
    expect(list, containsAll(['Δ°C', 'ΔK', 'Δ°F']));
    expect(list, isNot(contains('°C')));
    expect(list, isNot(contains('°F')));
  });

  test('a dimensionless variable offers no angle units', () {
    expect(choices('1'), ['1']);
  });

  test('an angle offers degrees and radians', () {
    expect(choices('deg'), containsAll(['deg', 'rad']));
  });
}
```

`app/test/features/calculator_controller_test.dart`:
```dart
import 'package:chemcal/core/formula_doc.dart';
import 'package:chemcal/features/calculator/calculator_controller.dart';
import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:flutter_test/flutter_test.dart';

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
  late CalculatorController c;
  setUp(() => c = CalculatorController(reynolds));

  test('starts solving for the first variable with defaults filled in', () {
    expect(c.unknown, 'Re');
    expect(c.input('rho').valueText, '998');
    expect(c.state, isA<CalcIncomplete>());
    expect((c.state as CalcIncomplete).missing, ['v', 'D', 'mu']);
  });

  test('computes once every input has a value', () {
    c.setValueText('v', '2');
    c.setValueText('D', '50');
    c.setUnit('D', 'mm');
    c.setValueText('mu', '1');
    c.setUnit('mu', 'cP');
    final state = c.state as CalcResult;
    expect(state.result.value, closeTo(99800, 1e-6));
  });

  test('half-typed numbers are incomplete, never an error', () {
    c.setValueText('v', '2');
    c.setValueText('D', '0.05');
    for (final partial in ['-', '.', '1e', '1e-']) {
      c.setValueText('mu', partial);
      expect(c.state, isA<CalcIncomplete>(), reason: partial);
    }
  });

  test('uncertainties propagate to the result', () {
    c.setValueText('v', '2');
    c.setUncertaintyText('v', '0.02');
    c.setValueText('D', '0.05');
    c.setValueText('mu', '0.001');
    final r = (c.state as CalcResult).result;
    expect(r.uncertainty / r.value, closeTo(0.01, 1e-9));
  });

  test('a negative uncertainty is an error naming the variable', () {
    c.setValueText('v', '2');
    c.setUncertaintyText('v', '-1');
    c.setValueText('D', '0.05');
    c.setValueText('mu', '0.001');
    expect((c.state as CalcError).message, contains('v'));
  });

  test('switching the unknown solves for another variable', () {
    c.setUnknown('D');
    c.setValueText('Re', '99800');
    c.setValueText('v', '2');
    c.setValueText('mu', '0.001');
    final r = (c.state as CalcResult).result;
    expect(r.unknown, 'D');
    expect(r.value, closeTo(0.05, 1e-12));
  });

  test('the unknown row unit is the output unit', () {
    c.setUnknown('D');
    c.setUnit('D', 'mm');
    c.setValueText('Re', '99800');
    c.setValueText('v', '2');
    c.setValueText('mu', '0.001');
    expect((c.state as CalcResult).result.value, closeTo(50, 1e-9));
  });

  test('an engine error surfaces as a readable message', () {
    c.setValueText('v', '2');
    c.setValueText('D', '0.05');
    c.setValueText('mu', '0');
    expect((c.state as CalcError).message, contains('zero'));
  });

  test('listeners are notified on every change', () {
    var calls = 0;
    c.addListener(() => calls++);
    c.setValueText('v', '2');
    c.setUnit('D', 'mm');
    c.setUnknown('mu');
    expect(calls, 3);
  });

  test('lastInputs carries what produced the current result', () {
    c.setValueText('v', '2');
    c.setValueText('D', '0.05');
    c.setValueText('mu', '0.001');
    expect(c.lastInputs.keys, containsAll(['rho', 'v', 'D', 'mu']));
    expect(c.lastInputs['v'], isA<InputValue>());
  });

  test('unit choices come from the declared unit', () {
    expect(c.unitChoices('D'), containsAll(['m', 'mm', 'in']));
  });
}
```

- [ ] **Step 2: Run them to make sure they fail**

Run: `cd app && flutter test test/core/unit_choices_test.dart test/features/calculator_controller_test.dart`
Expected: FAIL — files not found.

- [ ] **Step 3: Implement unit choices**

`app/lib/core/unit_choices.dart`:
```dart
import 'package:chemcal_engine/chemcal_engine.dart';

/// Units offered in pickers, in the order engineers reach for them. Only
/// those matching a variable's dimension are shown.
const List<String> commonUnits = [
  // length, area, volume
  'mm', 'cm', 'm', 'km', 'in', 'ft', 'm2', 'cm2', 'm3', 'L', 'mL', 'gal',
  // mass, amount
  'mg', 'g', 'kg', 't', 'lb', 'mmol', 'mol', 'kmol',
  // time
  's', 'min', 'h', 'd',
  // pressure
  'Pa', 'kPa', 'MPa', 'bar', 'mbar', 'atm', 'psi', 'mmHg',
  // energy, power
  'J', 'kJ', 'MJ', 'cal', 'kcal', 'Btu', 'W', 'kW', 'MW',
  // flow, velocity
  'm3/s', 'm3/h', 'L/min', 'L/s', 'kg/s', 'kg/h', 'm/s', 'km/h', 'ft/s',
  // density, concentration, molar
  'kg/m3', 'g/cm3', 'g/L', 'mol/L', 'mol/m3', 'kg/mol', 'g/mol',
  'J/mol', 'kJ/mol', 'J/(mol*K)',
  // viscosity
  'Pa*s', 'mPa*s', 'cP',
  // thermal
  'J/(kg*K)', 'kJ/(kg*K)', 'W/(m*K)', 'W/(m2*K)',
  // temperature
  'K', '°C', '°F', 'ΔK', 'Δ°C', 'Δ°F',
  // force
  'N', 'kN',
];

const Set<String> _angles = {'deg', 'rad', '°'};

/// Units a variable declared in [declared] may be entered in.
///
/// An absolute temperature never offers a difference unit, and a
/// difference never offers °C or °F: entering a 10-degree rise as "10 °C"
/// would silently become 283.15 K.
List<String> unitChoicesFor(String declared, UnitRegistry registry) {
  final base = registry.parse(declared);
  if (base.dimension.isDimensionless) {
    return _angles.contains(declared) ? [declared, ...{'deg', 'rad'}.difference({declared})] : [declared];
  }
  bool fits(Unit u) =>
      u.dimension == base.dimension && (base.isDelta ? !u.isAffine : !u.isDelta);

  final out = <String>[declared];
  void add(String symbol) {
    if (out.contains(symbol)) return;
    try {
      if (fits(registry.parse(symbol))) out.add(symbol);
    } on ChemCalError {
      // A common unit the registry does not know is simply not offered.
    }
  }

  commonUnits.forEach(add);
  for (final unit in registry.unitsFor(base.dimension)) {
    add(unit.symbol);
  }
  return out;
}
```

- [ ] **Step 4: Implement the calculator controller**

`app/lib/features/calculator/calculator_controller.dart`:
```dart
import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:flutter/foundation.dart';

import '../../core/formula_doc.dart';
import '../../core/numbers.dart';
import '../../core/unit_choices.dart';

sealed class CalcState {
  const CalcState();
}

/// Some inputs are empty or half-typed. Not an error.
final class CalcIncomplete extends CalcState {
  const CalcIncomplete(this.missing);
  final List<String> missing;
}

final class CalcError extends CalcState {
  const CalcError(this.message);
  final String message;
}

final class CalcResult extends CalcState {
  const CalcResult(this.result);
  final SolveResult result;
}

class VariableInput {
  VariableInput({required this.unit, this.valueText = '', this.uncertaintyText = ''});
  String valueText;
  String uncertaintyText;
  String unit;
}

/// All calculator-screen logic, free of widgets so it can be tested
/// directly. Recomputes on every change; the engine is fast enough that
/// even a numeric solve keeps up with typing.
class CalculatorController extends ChangeNotifier {
  CalculatorController(this.doc, {UnitRegistry? registry})
      : registry = registry ?? UnitRegistry.standard() {
    formula = doc.toEngine(registry: this.registry);
    for (final v in doc.variables) {
      _inputs[v.symbol] = VariableInput(
        unit: v.unit,
        valueText: v.defaultValue == null
            ? ''
            : formatValue(v.defaultValue!, sigFigs: 15, plain: true),
        uncertaintyText: v.defaultUncertainty == 0
            ? ''
            : formatValue(v.defaultUncertainty, sigFigs: 15, plain: true),
      );
    }
    _unknown = doc.variables.first.symbol;
    _recompute();
  }

  final FormulaDoc doc;
  final UnitRegistry registry;
  late final Formula formula;

  final Map<String, VariableInput> _inputs = {};
  final Map<String, List<String>> _choices = {};
  late String _unknown;
  CalcState _state = const CalcIncomplete([]);
  Map<String, InputValue> _lastInputs = const {};

  String get unknown => _unknown;
  CalcState get state => _state;
  Map<String, InputValue> get lastInputs => _lastInputs;
  VariableInput input(String symbol) => _inputs[symbol]!;

  List<String> unitChoices(String symbol) => _choices.putIfAbsent(
        symbol,
        () => unitChoicesFor(formula.variable(symbol).unit, registry),
      );

  void setUnknown(String symbol) {
    _unknown = symbol;
    _changed();
  }

  void setValueText(String symbol, String text) {
    _inputs[symbol]!.valueText = text;
    _changed();
  }

  void setUncertaintyText(String symbol, String text) {
    _inputs[symbol]!.uncertaintyText = text;
    _changed();
  }

  void setUnit(String symbol, String unit) {
    _inputs[symbol]!.unit = unit;
    _changed();
  }

  void _changed() {
    _recompute();
    notifyListeners();
  }

  void _recompute() {
    final missing = <String>[];
    final values = <String, InputValue>{};
    for (final v in doc.variables) {
      if (v.symbol == _unknown) continue;
      final input = _inputs[v.symbol]!;
      final value = parseUserNumber(input.valueText);
      var uncertainty = 0.0;
      if (input.uncertaintyText.trim().isNotEmpty) {
        final parsed = parseUserNumber(input.uncertaintyText);
        if (parsed == null) {
          missing.add(v.symbol);
          continue;
        }
        if (parsed < 0) {
          _state = CalcError('the uncertainty of ${v.symbol} cannot be negative');
          return;
        }
        uncertainty = parsed;
      }
      if (value == null) {
        missing.add(v.symbol);
        continue;
      }
      values[v.symbol] = InputValue(value, uncertainty: uncertainty, unit: input.unit);
    }
    if (missing.isNotEmpty) {
      _state = CalcIncomplete(missing);
      return;
    }
    try {
      _state = CalcResult(solveFormula(
        formula,
        _unknown,
        values,
        registry: registry,
        outputUnit: _inputs[_unknown]!.unit,
        guess: parseUserNumber(_inputs[_unknown]!.valueText),
      ));
      _lastInputs = Map.unmodifiable(values);
    } on ChemCalError catch (e) {
      _state = CalcError(e.message);
    }
  }
}
```

The "half-typed" test types into `mu` after `v` and `D` are set, so `missing` is `['mu']` and the state is incomplete. That is the behaviour Review Focus 2 asks for.

- [ ] **Step 5: Run the tests and the analyzer**

Run: `cd app && flutter test test/core/unit_choices_test.dart test/features/calculator_controller_test.dart && flutter analyze`
Expected: all PASS, `No issues found!`

- [ ] **Step 6: Commit**

```bash
git add -A
git commit -m "feat(app): add unit choices and calculator controller"
```

---

## Task 7: Editor controller

**Files:**
- Create: `app/lib/features/editor/editor_controller.dart`
- Test: `app/test/features/editor_controller_test.dart`

**Interfaces:**
- Consumes: `FormulaDoc`, `VariableDoc`, `newId`, engine `tokenize`, `TokenKind`, `physicalConstants`, `ChemCalError`, `UnitRegistry`
- Produces: `class EditorController extends ChangeNotifier`:
  - `EditorController({FormulaDoc? initial, UnitRegistry? registry})`
  - getters `name`, `category`, `description`, `expression`, `List<VariableDoc> variables`, `String? problem`, `bool isValid`, `bool isEditing`
  - `setName`, `setCategory`, `setDescription`, `setExpression(String)`, `updateVariable(String symbol, VariableDoc Function(VariableDoc) change)`
  - `FormulaDoc build()` — throws `StateError` when invalid; keeps the original id when editing
- Variable rows follow the expression. They are listed in order of first appearance, and a name used as a function call is excluded. A physical constant (`R`, `pi`, …) is excluded unless it already has a row. Rows for symbols that remain keep their units and names. New symbols get unit `1`. While the expression cannot be tokenized (mid-typing), the rows are left unchanged.
- Problem order: the expression and engine problems are reported before the missing name, so the feedback stays useful while the formula is being typed.

- [ ] **Step 1: Write the failing test**

`app/test/features/editor_controller_test.dart`:
```dart
import 'package:chemcal/core/formula_doc.dart';
import 'package:chemcal/features/editor/editor_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a new editor is invalid and says what to do', () {
    final e = EditorController();
    expect(e.isValid, isFalse);
    expect(e.problem, contains('formula'));
    expect(e.isEditing, isFalse);
  });

  test('variables follow the expression in order of appearance', () {
    final e = EditorController()..setExpression('Re = rho * v * D / mu');
    expect(e.variables.map((v) => v.symbol), ['Re', 'rho', 'v', 'D', 'mu']);
    expect(e.variables.every((v) => v.unit == '1'), isTrue);
  });

  test('constants and function names do not become variables', () {
    final e = EditorController()..setExpression('k = A * exp(-Ea / (R * T))');
    expect(e.variables.map((v) => v.symbol), ['k', 'A', 'Ea', 'T']);
  });

  test('a repeated symbol appears once', () {
    final e = EditorController()..setExpression('y = x * x + x');
    expect(e.variables.map((v) => v.symbol), ['y', 'x']);
  });

  test('editing the expression keeps the details of surviving variables', () {
    final e = EditorController()..setExpression('y = a * b');
    e.updateVariable('a', (v) => v.copyWith(unit: 'm', name: 'Length'));
    e.setExpression('y = a * c');
    final a = e.variables.firstWhere((v) => v.symbol == 'a');
    expect(a.unit, 'm');
    expect(a.name, 'Length');
    expect(e.variables.map((v) => v.symbol), ['y', 'a', 'c']);
  });

  test('a half-typed expression leaves the variables alone', () {
    final e = EditorController()..setExpression('y = a * b');
    e.setExpression('y = a * b + "');
    expect(e.variables.map((v) => v.symbol), ['y', 'a', 'b']);
    expect(e.isValid, isFalse);
  });

  test('a dimension mismatch is reported in the engine\'s words', () {
    final e = EditorController()
      ..setName('Reynolds')
      ..setExpression('Re = rho * v * D / mu')
      ..updateVariable('rho', (v) => v.copyWith(unit: 'kg/m3'));
    expect(e.problem, contains('left side'));
  });

  test('a valid formula with no name asks for a name', () {
    final e = EditorController()..setExpression('y = 2 * x');
    expect(e.problem, contains('name'));
    e.setName('Doubling');
    expect(e.isValid, isTrue);
    expect(e.problem, isNull);
  });

  test('build produces a document that round-trips through the engine', () {
    final e = EditorController()
      ..setName('Reynolds')
      ..setCategory('Fluids')
      ..setExpression('Re = rho * v * D / mu')
      ..updateVariable('rho', (v) => v.copyWith(unit: 'kg/m3'))
      ..updateVariable('v', (v) => v.copyWith(unit: 'm/s'))
      ..updateVariable('D', (v) => v.copyWith(unit: 'm'))
      ..updateVariable('mu', (v) => v.copyWith(unit: 'Pa*s'));
    expect(e.isValid, isTrue);
    final doc = e.build();
    expect(doc.category, 'Fluids');
    expect(() => doc.toEngine(), returnsNormally);
  });

  test('building an invalid formula is a programming error', () {
    expect(() => EditorController().build(), throwsStateError);
  });

  test('editing an existing formula keeps its id', () {
    const original = FormulaDoc(
      id: 'keep-me',
      name: 'Doubling',
      expression: 'y = 2 * x',
      variables: [VariableDoc(symbol: 'y', unit: 'm'), VariableDoc(symbol: 'x', unit: 'm')],
    );
    final e = EditorController(initial: original);
    expect(e.isEditing, isTrue);
    expect(e.isValid, isTrue);
    e.setName('Doubled');
    expect(e.build().id, 'keep-me');
  });

  test('an existing variable named like a constant is kept', () {
    const original = FormulaDoc(
      id: 'ohm',
      name: 'Ohm',
      expression: 'V = I * R',
      variables: [
        VariableDoc(symbol: 'V', unit: '1'),
        VariableDoc(symbol: 'I', unit: '1'),
        VariableDoc(symbol: 'R', unit: '1'),
      ],
    );
    final e = EditorController(initial: original)..setExpression('V = I * R + 0');
    expect(e.variables.map((v) => v.symbol), ['V', 'I', 'R']);
  });
}
```

- [ ] **Step 2: Run it to make sure it fails**

Run: `cd app && flutter test test/features/editor_controller_test.dart`
Expected: FAIL — `editor_controller.dart` not found.

- [ ] **Step 3: Implement**

`app/lib/features/editor/editor_controller.dart`:
```dart
import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:flutter/foundation.dart';

import '../../core/formula_doc.dart';

class EditorController extends ChangeNotifier {
  EditorController({FormulaDoc? initial, UnitRegistry? registry})
      : _registry = registry ?? UnitRegistry.standard(),
        _id = initial?.id ?? newId(),
        isEditing = initial != null,
        _catalogueId = initial?.catalogueId,
        _catalogueVersion = initial?.catalogueVersion,
        _name = initial?.name ?? '',
        _category = initial?.category ?? '',
        _description = initial?.description ?? '',
        _expression = initial?.expression ?? '',
        _variables = [...?initial?.variables] {
    _validate();
  }

  final UnitRegistry _registry;
  final String _id;
  final String? _catalogueId;
  final int? _catalogueVersion;
  final bool isEditing;

  String _name;
  String _category;
  String _description;
  String _expression;
  List<VariableDoc> _variables;
  String? _problem;

  String get name => _name;
  String get category => _category;
  String get description => _description;
  String get expression => _expression;
  List<VariableDoc> get variables => List.unmodifiable(_variables);
  String? get problem => _problem;
  bool get isValid => _problem == null;

  void setName(String value) => _update(() => _name = value);
  void setCategory(String value) => _update(() => _category = value);
  void setDescription(String value) => _update(() => _description = value);

  void setExpression(String value) => _update(() {
        _expression = value;
        _syncVariables();
      });

  void updateVariable(String symbol, VariableDoc Function(VariableDoc) change) =>
      _update(() {
        _variables = [
          for (final v in _variables) v.symbol == symbol ? change(v) : v,
        ];
      });

  FormulaDoc build() {
    if (!isValid) throw StateError(_problem!);
    return _draft();
  }

  FormulaDoc _draft() => FormulaDoc(
        id: _id,
        name: _name.trim(),
        category: _category.trim(),
        description: _description.trim(),
        expression: _expression.trim(),
        variables: _variables,
        catalogueId: _catalogueId,
        catalogueVersion: _catalogueVersion,
      );

  void _update(void Function() change) {
    change();
    _validate();
    notifyListeners();
  }

  /// Rebuilds the variable rows from the expression's identifiers, in order
  /// of first appearance. Leaves rows alone while the text cannot be
  /// tokenized, so a half-typed expression does not wipe the user's units.
  void _syncVariables() {
    final List<Token> tokens;
    try {
      tokens = tokenize(_expression);
    } on ChemCalError {
      return;
    }
    final existing = {for (final v in _variables) v.symbol: v};
    final seen = <String>[];
    for (var i = 0; i < tokens.length; i++) {
      final t = tokens[i];
      if (t.kind != TokenKind.identifier) continue;
      final isCall = i + 1 < tokens.length && tokens[i + 1].kind == TokenKind.lparen;
      if (isCall || seen.contains(t.text)) continue;
      if (physicalConstants.containsKey(t.text) && !existing.containsKey(t.text)) {
        continue;
      }
      seen.add(t.text);
    }
    _variables = [
      for (final symbol in seen) existing[symbol] ?? VariableDoc(symbol: symbol, unit: '1'),
    ];
  }

  void _validate() {
    if (_expression.trim().isEmpty) {
      _problem = 'Write the formula, for example  Re = rho * v * D / mu';
      return;
    }
    try {
      _draft().toEngine(registry: _registry);
    } on ChemCalError catch (e) {
      _problem = e.message;
      return;
    }
    _problem = _name.trim().isEmpty ? 'Give the formula a name' : null;
  }
}
```

- [ ] **Step 4: Run the tests and the analyzer**

Run: `cd app && flutter test test/features/editor_controller_test.dart && flutter analyze`
Expected: all PASS, `No issues found!`

- [ ] **Step 5: Commit**

```bash
git add -A
git commit -m "feat(app): add editor controller with live validation"
```

---

## Task 8: Theme, AppScope and the formula list

**Files:**
- Create: `app/lib/ui/theme.dart`, `app/lib/app_scope.dart`, `app/lib/features/home/formula_list_screen.dart`
- Modify: `app/lib/app.dart` (replace the placeholder with `ChemCalApp`), `app/lib/main.dart`
- Modify: `app/test/smoke_test.dart`
- Create: `app/test/support/test_services.dart`
- Test: `app/test/features/formula_list_screen_test.dart`

**Interfaces:**
- Produces:
  - `ThemeData buildTheme(Brightness brightness)`, `ThemeMode themeModeFor(ThemeChoice choice)`
  - `class AppServices({required AppDatabase database, UnitRegistry? registry})` exposing `database`, `formulas`, `history`, `settings`, `registry`
  - `class AppScope extends InheritedWidget` with `static AppServices of(BuildContext)`
  - `class ChemCalApp(AppServices services)` — the root widget
  - `class FormulaListScreen` — search, list, favourite toggle, edit/delete menu, empty states, "New formula" button
  - Test helper `AppServices memoryServices()`
- Navigation targets `CalculatorScreen(doc)` (Task 9) and `FormulaEditorScreen({FormulaDoc? initial})` (Task 10). Create both as minimal placeholder `Scaffold`s in this task, under `app/lib/features/calculator/calculator_screen.dart` and `app/lib/features/editor/formula_editor_screen.dart`, so the list compiles. Tasks 9 and 10 replace their bodies.

- [ ] **Step 1: Write the failing tests**

`app/test/support/test_services.dart`:
```dart
import 'package:chemcal/app_scope.dart';
import 'package:chemcal/data/database.dart';

AppServices memoryServices() => AppServices(database: AppDatabase.memory());
```

`app/test/smoke_test.dart` (replace):
```dart
import 'package:chemcal/app.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_services.dart';

void main() {
  testWidgets('the app boots to the formula list', (tester) async {
    final services = memoryServices();
    await tester.pumpWidget(ChemCalApp(services: services));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.text('ChemCal'), findsOneWidget);
    expect(find.text('No formulas yet'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(services.database.close);
  });
}
```
Add `import 'package:flutter/widgets.dart';` for `SizedBox`.

`app/test/features/formula_list_screen_test.dart`:
```dart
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
      variables: const [VariableDoc(symbol: 'y', unit: '1'), VariableDoc(symbol: 'x', unit: '1')],
    );

Future<void> settle(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
  await tester.pumpAndSettle();
}

void main() {
  late AppServices services;

  Future<void> start(WidgetTester tester, [List<FormulaDoc> docs = const []]) async {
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

  testWidgets('saved formulas are listed with their expression', (tester) async {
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
```

- [ ] **Step 2: Run them to make sure they fail**

Run: `cd app && flutter test test/smoke_test.dart test/features/formula_list_screen_test.dart`
Expected: FAIL — `ChemCalApp`, `AppServices` not found.

- [ ] **Step 3: Implement the theme**

`app/lib/ui/theme.dart`:
```dart
import 'package:flutter/material.dart';

import '../data/settings_repository.dart';

/// High-contrast Material 3 theme. Field use means sunlight, gloves and
/// dirty screens: contrast is raised and controls are at least 56 dp tall.
ThemeData buildTheme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF00897B),
    brightness: brightness,
    contrastLevel: 1.0,
  );
  return ThemeData(
    colorScheme: scheme,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(64, 56)),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
      isDense: false,
    ),
    listTileTheme: const ListTileThemeData(minVerticalPadding: 12),
  );
}

ThemeMode themeModeFor(ThemeChoice choice) => switch (choice) {
      ThemeChoice.dark => ThemeMode.dark,
      ThemeChoice.light => ThemeMode.light,
      ThemeChoice.system => ThemeMode.system,
    };
```

- [ ] **Step 4: Implement AppScope**

`app/lib/app_scope.dart`:
```dart
import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:flutter/widgets.dart';

import 'data/database.dart';
import 'data/formula_repository.dart';
import 'data/history_repository.dart';
import 'data/settings_repository.dart';

/// Everything a screen needs from outside itself.
class AppServices {
  AppServices({required this.database, UnitRegistry? registry})
      : registry = registry ?? UnitRegistry.standard(),
        formulas = FormulaRepository(database),
        history = HistoryRepository(database),
        settings = SettingsRepository(database);

  final AppDatabase database;
  final UnitRegistry registry;
  final FormulaRepository formulas;
  final HistoryRepository history;
  final SettingsRepository settings;
}

class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.services, required super.child});

  final AppServices services;

  static AppServices of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope is missing above this widget');
    return scope!.services;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) => services != oldWidget.services;
}
```

- [ ] **Step 5: Implement the root widget and entry point**

`app/lib/app.dart` (replace):
```dart
import 'package:flutter/material.dart';

import 'app_scope.dart';
import 'data/settings_repository.dart';
import 'features/home/formula_list_screen.dart';
import 'ui/theme.dart';

class ChemCalApp extends StatelessWidget {
  const ChemCalApp({super.key, required this.services});

  final AppServices services;

  @override
  Widget build(BuildContext context) => AppScope(
        services: services,
        child: StreamBuilder<ThemeChoice>(
          stream: services.settings.watchTheme(),
          initialData: ThemeChoice.dark,
          builder: (context, snapshot) => MaterialApp(
            title: 'ChemCal',
            debugShowCheckedModeBanner: false,
            theme: buildTheme(Brightness.light),
            darkTheme: buildTheme(Brightness.dark),
            themeMode: themeModeFor(snapshot.data ?? ThemeChoice.dark),
            home: const FormulaListScreen(),
          ),
        ),
      );
}
```

`app/lib/main.dart` (replace):
```dart
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'app_scope.dart';
import 'data/database.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final database = AppDatabase(driftDatabase(name: 'chemcal'));
  runApp(ChemCalApp(services: AppServices(database: database)));
}
```

- [ ] **Step 6: Create the two navigation placeholders**

`app/lib/features/calculator/calculator_screen.dart`:
```dart
import 'package:flutter/material.dart';

import '../../core/formula_doc.dart';

class CalculatorScreen extends StatelessWidget {
  const CalculatorScreen({super.key, required this.doc});
  final FormulaDoc doc;

  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: Text(doc.name)));
}
```

`app/lib/features/editor/formula_editor_screen.dart`:
```dart
import 'package:flutter/material.dart';

import '../../core/formula_doc.dart';

class FormulaEditorScreen extends StatelessWidget {
  const FormulaEditorScreen({super.key, this.initial});
  final FormulaDoc? initial;

  @override
  Widget build(BuildContext context) =>
      Scaffold(appBar: AppBar(title: Text(initial == null ? 'New formula' : 'Edit formula')));
}
```

- [ ] **Step 7: Implement the formula list**

`app/lib/features/home/formula_list_screen.dart`:
```dart
import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../core/formula_doc.dart';
import '../../data/formula_repository.dart';
import '../calculator/calculator_screen.dart';
import '../editor/formula_editor_screen.dart';

class FormulaListScreen extends StatefulWidget {
  const FormulaListScreen({super.key});

  @override
  State<FormulaListScreen> createState() => _FormulaListScreenState();
}

class _FormulaListScreenState extends State<FormulaListScreen> {
  String _query = '';
  Stream<List<FormulaEntry>>? _stream;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _stream ??= AppScope.of(context).formulas.watchAll();
  }

  void _search(String query) => setState(() {
        _query = query;
        _stream = AppScope.of(context).formulas.watchAll(query: query);
      });

  Future<void> _open(FormulaDoc doc) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => CalculatorScreen(doc: doc)));

  Future<void> _edit([FormulaDoc? doc]) => Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => FormulaEditorScreen(initial: doc)));

  Future<void> _confirmDelete(FormulaDoc doc) async {
    final services = AppScope.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete "${doc.name}"?'),
        content: const Text('Saved history for this formula is kept.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );
    if (confirmed ?? false) await services.formulas.delete(doc.id);
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('ChemCal')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _edit,
        icon: const Icon(Icons.add),
        label: const Text('New formula'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              key: const Key('formula-search'),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search formulas',
              ),
              onChanged: _search,
            ),
          ),
          Expanded(
            child: StreamBuilder<List<FormulaEntry>>(
              stream: _stream,
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final entries = snapshot.data!;
                if (entries.isEmpty) return _EmptyState(query: _query);
                return ListView.builder(
                  padding: const EdgeInsets.only(bottom: 96),
                  itemCount: entries.length,
                  itemBuilder: (context, i) {
                    final entry = entries[i];
                    final doc = entry.doc;
                    return ListTile(
                      leading: IconButton(
                        key: Key('favourite-${doc.id}'),
                        tooltip: entry.favourite ? 'Unstar' : 'Star',
                        icon: Icon(entry.favourite ? Icons.star : Icons.star_border),
                        onPressed: () => services.formulas.setFavourite(doc.id, !entry.favourite),
                      ),
                      title: Text(doc.name),
                      subtitle: Text(
                        doc.expression,
                        style: const TextStyle(fontFamily: 'monospace'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => _open(doc),
                      trailing: PopupMenuButton<String>(
                        key: Key('menu-${doc.id}'),
                        onSelected: (choice) =>
                            choice == 'edit' ? _edit(doc) : _confirmDelete(doc),
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'edit', child: Text('Edit')),
                          PopupMenuItem(value: 'delete', child: Text('Delete')),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.query});
  final String query;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: query.isEmpty
              ? [
                  Text('No formulas yet', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 8),
                  const Text('Tap New formula to write your first one.', textAlign: TextAlign.center),
                ]
              : [Text('No formulas match "$query"', style: theme.textTheme.titleMedium)],
        ),
      ),
    );
  }
}
```

- [ ] **Step 8: Run the tests and the analyzer**

Run: `cd app && flutter test && flutter analyze`
Expected: all PASS, `No issues found!`

- [ ] **Step 9: Commit**

```bash
git add -A
git commit -m "feat(app): add theme, app scope and formula list screen"
```

---

## Task 9: Calculator screen

**Files:**
- Modify: `app/lib/features/calculator/calculator_screen.dart` (replace the placeholder)
- Test: `app/test/features/calculator_screen_test.dart`

**Interfaces:**
- Consumes: `CalculatorController` (Task 6), `formatWithUncertainty` (Task 2), `AppScope` (Task 8), `HistoryRepository.record` (Task 5), `FormulaEditorScreen` (Task 10)
- Produces: `CalculatorScreen({required FormulaDoc doc})`.
  - The result panel is pinned at the top and the variables scroll beneath it (spec §8).
  - Each variable row has a symbol chip (tap to solve for it), a value field `Key('value-<symbol>')`, a unit dropdown `Key('unit-<symbol>')`, and a ± toggle that reveals `Key('uncertainty-<symbol>')`.
  - The result shows `Key('result-text')`; "Save to history" is `Key('save-history')`, enabled only with a result.

- [ ] **Step 1: Write the failing test**

`app/test/features/calculator_screen_test.dart`:
```dart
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
    await tester.pumpWidget(AppScope(
      services: services,
      child: MaterialApp(theme: buildTheme(Brightness.dark), home: const CalculatorScreen(doc: reynolds)),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> stop(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(services.database.close);
  }

  testWidgets('asks for the missing inputs first', (tester) async {
    await start(tester);
    expect(find.textContaining('Enter v, D, mu'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('save-history'))).onPressed, isNull);
    await stop(tester);
  });

  testWidgets('shows the result as soon as the inputs are complete', (tester) async {
    await start(tester);
    await tester.enterText(find.byKey(const Key('value-v')), '2');
    await tester.enterText(find.byKey(const Key('value-D')), '0.05');
    await tester.enterText(find.byKey(const Key('value-mu')), '0.001');
    await tester.pumpAndSettle();
    expect(find.text('99800'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('shows value ± uncertainty when an input has one', (tester) async {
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
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.text('Saved to history'), findsOneWidget);
    final records = await tester.runAsync(() => services.history.watchRecent().first);
    expect(records!.single.value, closeTo(99800, 1e-6));
    await stop(tester);
  });
}
```

- [ ] **Step 2: Run it to make sure it fails**

Run: `cd app && flutter test test/features/calculator_screen_test.dart`
Expected: FAIL — keys not found (the placeholder screen has no fields).

- [ ] **Step 3: Implement**

`app/lib/features/calculator/calculator_screen.dart` (replace):
```dart
import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../core/formula_doc.dart';
import '../../core/numbers.dart';
import '../editor/formula_editor_screen.dart';
import 'calculator_controller.dart';

class CalculatorScreen extends StatefulWidget {
  const CalculatorScreen({super.key, required this.doc});
  final FormulaDoc doc;

  @override
  State<CalculatorScreen> createState() => _CalculatorScreenState();
}

class _CalculatorScreenState extends State<CalculatorScreen> {
  CalculatorController? _controller;
  late FormulaDoc _doc = widget.doc;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller ??= CalculatorController(_doc, registry: AppScope.of(context).registry);
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _edit() async {
    final updated = await Navigator.of(context).push<FormulaDoc>(
      MaterialPageRoute(builder: (_) => FormulaEditorScreen(initial: _doc)),
    );
    if (updated == null || !mounted) return;
    setState(() {
      _controller?.dispose();
      _doc = updated;
      _controller = CalculatorController(updated, registry: AppScope.of(context).registry);
    });
  }

  Future<void> _save(CalcResult state) async {
    final controller = _controller!;
    await AppScope.of(context).history.record(
          formula: _doc,
          unknown: controller.unknown,
          inputs: controller.lastInputs,
          result: state.result,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Saved to history')));
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller!;
    return Scaffold(
      appBar: AppBar(
        title: Text(_doc.name),
        actions: [
          IconButton(tooltip: 'Edit formula', icon: const Icon(Icons.edit), onPressed: _edit),
        ],
      ),
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final state = controller.state;
          return Column(
            children: [
              _ResultPanel(controller: controller),
              const Divider(height: 1),
              Expanded(
                child: ListView(
                  key: ValueKey(_doc.hashCode),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  children: [
                    Text(_doc.expression,
                        style: const TextStyle(fontFamily: 'monospace', fontSize: 16)),
                    const SizedBox(height: 12),
                    for (final v in _doc.variables)
                      _VariableRow(key: ValueKey('row-${v.symbol}'), controller: controller, variable: v),
                  ],
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: const Key('save-history'),
                      onPressed: state is CalcResult ? () => _save(state) : null,
                      icon: const Icon(Icons.bookmark_add_outlined),
                      label: const Text('Save to history'),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ResultPanel extends StatelessWidget {
  const _ResultPanel({required this.controller});
  final CalculatorController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = controller.state;
    final unknown = controller.unknown;
    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: switch (state) {
          CalcResult(:final result) => StreamBuilder<int>(
              stream: AppScope.of(context).settings.watchSigFigs(),
              initialData: 6,
              builder: (context, sig) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$unknown =', style: theme.textTheme.titleMedium),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: SelectableText(
                          formatWithUncertainty(result.value, result.uncertainty,
                              exactSigFigs: sig.data ?? 6),
                          key: const Key('result-text'),
                          style: theme.textTheme.headlineMedium,
                        ),
                      ),
                      _UnitPicker(controller: controller, symbol: unknown),
                    ],
                  ),
                  if (result.method.name == 'numeric')
                    Text('Solved numerically', style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          CalcIncomplete(:final missing) => Text(
              missing.isEmpty ? 'Ready' : 'Enter ${missing.join(', ')} to calculate $unknown',
              style: theme.textTheme.titleMedium,
            ),
          CalcError(:final message) => Row(
              children: [
                Icon(Icons.error_outline, color: theme.colorScheme.error),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(message,
                      style: theme.textTheme.titleMedium?.copyWith(color: theme.colorScheme.error)),
                ),
              ],
            ),
        },
      ),
    );
  }
}

class _UnitPicker extends StatelessWidget {
  const _UnitPicker({required this.controller, required this.symbol});
  final CalculatorController controller;
  final String symbol;

  @override
  Widget build(BuildContext context) => DropdownButton<String>(
        key: Key('unit-$symbol'),
        value: controller.input(symbol).unit,
        items: [
          for (final u in controller.unitChoices(symbol))
            DropdownMenuItem(value: u, child: Text(u == '1' ? '—' : u)),
        ],
        onChanged: (u) => u == null ? null : controller.setUnit(symbol, u),
      );
}

class _VariableRow extends StatefulWidget {
  const _VariableRow({super.key, required this.controller, required this.variable});
  final CalculatorController controller;
  final VariableDoc variable;

  @override
  State<_VariableRow> createState() => _VariableRowState();
}

class _VariableRowState extends State<_VariableRow> {
  late final TextEditingController _value;
  late final TextEditingController _uncertainty;
  late bool _showUncertainty;

  String get _symbol => widget.variable.symbol;

  @override
  void initState() {
    super.initState();
    final input = widget.controller.input(_symbol);
    _value = TextEditingController(text: input.valueText);
    _uncertainty = TextEditingController(text: input.uncertaintyText);
    _showUncertainty = input.uncertaintyText.isNotEmpty;
  }

  @override
  void dispose() {
    _value.dispose();
    _uncertainty.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final isUnknown = controller.unknown == _symbol;
    final label = widget.variable.name.isEmpty ? _symbol : '$_symbol  ·  ${widget.variable.name}';
    const keyboard = TextInputType.numberWithOptions(decimal: true, signed: true);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ChoiceChip(
                key: Key('chip-$_symbol'),
                label: Text(_symbol),
                selected: isUnknown,
                tooltip: isUnknown ? 'Solving for $_symbol' : 'Solve for $_symbol',
                onSelected: (_) => controller.setUnknown(_symbol),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: isUnknown
                    ? Text('Solving for this', style: Theme.of(context).textTheme.bodyLarge)
                    : TextField(
                        key: Key('value-$_symbol'),
                        controller: _value,
                        keyboardType: keyboard,
                        decoration: InputDecoration(labelText: label),
                        onChanged: (t) => controller.setValueText(_symbol, t),
                      ),
              ),
              if (!isUnknown) ...[
                const SizedBox(width: 8),
                _UnitPicker(controller: controller, symbol: _symbol),
                IconButton(
                  key: Key('toggle-uncertainty-$_symbol'),
                  tooltip: 'Uncertainty',
                  icon: const Text('±', style: TextStyle(fontSize: 20)),
                  onPressed: () => setState(() => _showUncertainty = !_showUncertainty),
                ),
              ],
            ],
          ),
          if (!isUnknown && _showUncertainty)
            Padding(
              padding: const EdgeInsets.only(left: 72, top: 6, right: 56),
              child: TextField(
                key: Key('uncertainty-$_symbol'),
                controller: _uncertainty,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Standard uncertainty (±)',
                  helperText: 'Same unit as the value',
                ),
                onChanged: (t) => controller.setUncertaintyText(_symbol, t),
              ),
            ),
        ],
      ),
    );
  }
}
```

In the "tapping a symbol" test, the expected text `0.05` is the exact result `formatWithUncertainty(0.05, 0)` → `formatValue(0.05)` → `0.05`.

- [ ] **Step 4: Run the tests and the analyzer**

Run: `cd app && flutter test test/features/calculator_screen_test.dart && flutter analyze`
Expected: all PASS, `No issues found!`

- [ ] **Step 5: Commit**

```bash
git add -A
git commit -m "feat(app): add calculator screen with pinned result and history save"
```

---

## Task 10: Formula editor screen

**Files:**
- Modify: `app/lib/features/editor/formula_editor_screen.dart` (replace the placeholder)
- Test: `app/test/features/formula_editor_screen_test.dart`

**Interfaces:**
- Consumes: `EditorController` (Task 7), `FormulaRepository.save` (Task 4), `AppScope`
- Produces: `FormulaEditorScreen({FormulaDoc? initial})`. When saved, it pops with the saved `FormulaDoc`.
  - Keys: `editor-name`, `editor-category`, `editor-expression`, `editor-status`, `editor-save`; per variable `var-name-<s>`, `var-unit-<s>`, `var-default-<s>`, `var-uncertainty-<s>`.
  - A keypad row of insert chips (`^ * / ( ) sqrt( ln( exp( log10( MW("")`) inserts at the cursor.
  - A unit field shows an inline error when its text does not parse.

- [ ] **Step 1: Write the failing test**

`app/test/features/formula_editor_screen_test.dart`:
```dart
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
    await tester.pumpWidget(AppScope(
      services: services,
      child: MaterialApp(home: FormulaEditorScreen(initial: initial)),
    ));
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

  String status(WidgetTester tester) =>
      tester.widget<Text>(find.descendant(of: find.byKey(const Key('editor-status')), matching: find.byType(Text))).data!;

  testWidgets('typing an expression creates a row per variable', (tester) async {
    await start(tester);
    await type(tester, 'editor-expression', 'Re = rho * v * D / mu');
    for (final s in ['Re', 'rho', 'v', 'D', 'mu']) {
      expect(find.byKey(Key('var-unit-$s')), findsOneWidget, reason: s);
    }
    await stop(tester);
  });

  testWidgets('status explains the problem until the formula is valid', (tester) async {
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

  testWidgets('save is disabled until valid, then stores the formula', (tester) async {
    await start(tester);
    final save = find.byKey(const Key('editor-save'));
    expect(tester.widget<IconButton>(save).onPressed, isNull);
    await type(tester, 'editor-name', 'Doubling');
    await type(tester, 'editor-expression', 'y = 2 * x');
    await tester.tap(save);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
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
    final field = tester.widget<TextField>(find.byKey(const Key('editor-expression')));
    expect(field.controller!.text, 'y = xsqrt(');
    await stop(tester);
  });

  testWidgets('editing shows the existing formula', (tester) async {
    await start(tester,
        initial: const FormulaDoc(
          id: 'f',
          name: 'Doubling',
          expression: 'y = 2 * x',
          variables: [VariableDoc(symbol: 'y', unit: 'm'), VariableDoc(symbol: 'x', unit: 'm')],
        ));
    expect(find.text('Edit formula'), findsOneWidget);
    expect(find.text('Doubling'), findsOneWidget);
    expect(status(tester), 'Ready to save');
    await stop(tester);
  });
}
```

- [ ] **Step 2: Run it to make sure it fails**

Run: `cd app && flutter test test/features/formula_editor_screen_test.dart`
Expected: FAIL — keys not found.

- [ ] **Step 3: Implement**

`app/lib/features/editor/formula_editor_screen.dart` (replace):
```dart
import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../core/formula_doc.dart';
import '../../core/numbers.dart';
import 'editor_controller.dart';

const List<String> _keypad = ['^', '*', '/', '(', ')', 'sqrt(', 'ln(', 'exp(', 'log10(', 'MW("")'];

class FormulaEditorScreen extends StatefulWidget {
  const FormulaEditorScreen({super.key, this.initial});
  final FormulaDoc? initial;

  @override
  State<FormulaEditorScreen> createState() => _FormulaEditorScreenState();
}

class _FormulaEditorScreenState extends State<FormulaEditorScreen> {
  EditorController? _editor;
  late final TextEditingController _name = TextEditingController(text: widget.initial?.name);
  late final TextEditingController _category = TextEditingController(text: widget.initial?.category);
  late final TextEditingController _expression = TextEditingController(text: widget.initial?.expression);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _editor ??= EditorController(initial: widget.initial, registry: AppScope.of(context).registry);
  }

  @override
  void dispose() {
    _editor?.dispose();
    _name.dispose();
    _category.dispose();
    _expression.dispose();
    super.dispose();
  }

  void _insert(String snippet) {
    final text = _expression.text;
    final selection = _expression.selection;
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;
    final next = text.replaceRange(start, end, snippet);
    // Place the cursor inside MW("") so the formula can be typed straight away.
    final cursor = start + (snippet == 'MW("")' ? 4 : snippet.length);
    _expression.value = TextEditingValue(text: next, selection: TextSelection.collapsed(offset: cursor));
    _editor!.setExpression(next);
  }

  Future<void> _save() async {
    final services = AppScope.of(context);
    final doc = _editor!.build();
    try {
      await services.formulas.save(doc);
    } on ChemCalError catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    if (mounted) Navigator.of(context).pop(doc);
  }

  @override
  Widget build(BuildContext context) {
    final editor = _editor!;
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: editor,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: Text(editor.isEditing ? 'Edit formula' : 'New formula'),
          actions: [
            IconButton(
              key: const Key('editor-save'),
              tooltip: 'Save',
              icon: const Icon(Icons.check),
              onPressed: editor.isValid ? _save : null,
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              key: const Key('editor-name'),
              controller: _name,
              decoration: const InputDecoration(labelText: 'Name'),
              onChanged: editor.setName,
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('editor-category'),
              controller: _category,
              decoration: const InputDecoration(labelText: 'Category (optional)'),
              onChanged: editor.setCategory,
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('editor-expression'),
              controller: _expression,
              autocorrect: false,
              enableSuggestions: false,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 18),
              decoration: const InputDecoration(
                labelText: 'Formula',
                hintText: 'Re = rho * v * D / mu',
              ),
              onChanged: editor.setExpression,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final k in _keypad)
                  ActionChip(label: Text(k, style: const TextStyle(fontFamily: 'monospace')), onPressed: () => _insert(k)),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              key: const Key('editor-status'),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: editor.isValid ? theme.colorScheme.primaryContainer : theme.colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                editor.problem ?? 'Ready to save',
                style: TextStyle(
                  color: editor.isValid ? theme.colorScheme.onPrimaryContainer : theme.colorScheme.onErrorContainer,
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (editor.variables.isNotEmpty) Text('Variables', style: theme.textTheme.titleMedium),
            for (final v in editor.variables)
              _VariableCard(key: ValueKey('card-${v.symbol}'), editor: editor, variable: v),
            const SizedBox(height: 8),
            Text(
              'Use ΔK or Δ°C for a temperature difference, and K or °C for a temperature.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _VariableCard extends StatefulWidget {
  const _VariableCard({super.key, required this.editor, required this.variable});
  final EditorController editor;
  final VariableDoc variable;

  @override
  State<_VariableCard> createState() => _VariableCardState();
}

class _VariableCardState extends State<_VariableCard> {
  late final TextEditingController _name = TextEditingController(text: widget.variable.name);
  late final TextEditingController _unit = TextEditingController(text: widget.variable.unit);
  late final TextEditingController _default = TextEditingController(
      text: widget.variable.defaultValue == null ? '' : formatValue(widget.variable.defaultValue!, sigFigs: 15, plain: true));
  late final TextEditingController _uncertainty = TextEditingController(
      text: widget.variable.defaultUncertainty == 0 ? '' : formatValue(widget.variable.defaultUncertainty, sigFigs: 15, plain: true));
  String? _unitError;

  String get _symbol => widget.variable.symbol;

  @override
  void dispose() {
    _name.dispose();
    _unit.dispose();
    _default.dispose();
    _uncertainty.dispose();
    super.dispose();
  }

  void _setUnit(String text) {
    final registry = AppScope.of(context).registry;
    String? error;
    try {
      registry.parse(text.trim().isEmpty ? '1' : text.trim());
    } on ChemCalError {
      error = 'Unknown unit';
    }
    setState(() => _unitError = error);
    widget.editor.updateVariable(_symbol, (v) => v.copyWith(unit: text.trim().isEmpty ? '1' : text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    const numeric = TextInputType.numberWithOptions(decimal: true, signed: true);
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_symbol, style: const TextStyle(fontFamily: 'monospace', fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: Key('var-name-$_symbol'),
                    controller: _name,
                    decoration: const InputDecoration(labelText: 'Description'),
                    onChanged: (t) => widget.editor.updateVariable(_symbol, (v) => v.copyWith(name: t)),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 130,
                  child: TextField(
                    key: Key('var-unit-$_symbol'),
                    controller: _unit,
                    autocorrect: false,
                    decoration: InputDecoration(labelText: 'Unit', errorText: _unitError),
                    onChanged: _setUnit,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: Key('var-default-$_symbol'),
                    controller: _default,
                    keyboardType: numeric,
                    decoration: const InputDecoration(labelText: 'Default value'),
                    onChanged: (t) => widget.editor.updateVariable(
                        _symbol, (v) => v.copyWith(defaultValue: () => parseUserNumber(t))),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    key: Key('var-uncertainty-$_symbol'),
                    controller: _uncertainty,
                    keyboardType: numeric,
                    decoration: const InputDecoration(labelText: 'Default ±'),
                    onChanged: (t) => widget.editor.updateVariable(
                        _symbol, (v) => v.copyWith(defaultUncertainty: parseUserNumber(t)?.abs() ?? 0)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
```

- [ ] **Step 4: Run the tests and the analyzer**

Run: `cd app && flutter test test/features/formula_editor_screen_test.dart && flutter analyze`
Expected: all PASS, `No issues found!`

- [ ] **Step 5: Commit**

```bash
git add -A
git commit -m "feat(app): add formula editor screen with live validation"
```

---

## Task 11: End-to-end flow, release check, emulator run

**Files:**
- Test: `app/test/e2e_flow_test.dart`
- Create: `app/integration_test/app_flow_test.dart`
- Modify: `app/pubspec.yaml` (dev dependency `integration_test` from the Flutter SDK)

**Interfaces:**
- Consumes: everything in this plan.

- [ ] **Step 1: Write the whole-app widget test**

`app/test/e2e_flow_test.dart`:
```dart
import 'package:chemcal/app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_services.dart';

Future<void> settle(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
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
    await tester.enterText(find.byKey(const Key('editor-expression')), 'y = 2 * x');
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
```

- [ ] **Step 2: Run it**

Run: `cd app && flutter test test/e2e_flow_test.dart`
Expected: PASS. A failure here is an integration gap between tasks; fix it in the task that owns the code.

- [ ] **Step 3: Add the on-device test**

```bash
cd app && flutter pub add 'dev:integration_test:{"sdk":"flutter"}'
```

`app/integration_test/app_flow_test.dart`:
```dart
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
```

- [ ] **Step 4: Confirm the release manifest has no INTERNET permission**

```bash
cd app && flutter build apk --release
"$LOCALAPPDATA/Android/Sdk/build-tools/36.0.0/aapt.exe" dump permissions build/app/outputs/flutter-apk/app-release.apk
```
Expected: no line containing `android.permission.INTERNET`. Flutter's template signs release builds with the debug key until Plan 4 adds a real keystore. That is fine for this check.

- [ ] **Step 5: Run on the emulator**

```bash
"$LOCALAPPDATA/Android/Sdk/emulator/emulator.exe" -avd flutter_emulator -no-audio -no-boot-anim &
adb wait-for-device
adb shell 'while [ "$(getprop sys.boot_completed)" != "1" ]; do sleep 2; done'
cd app && flutter test integration_test/app_flow_test.dart -d emulator-5554
```
Expected: `All tests passed!`. Then install the release APK and take a screenshot for the record:
```bash
adb install -r build/app/outputs/flutter-apk/app-release.apk
adb shell am start -n com.chemcal.chemcal/.MainActivity
adb exec-out screencap -p > ../docs/screenshots/plan2-home.png
```

- [ ] **Step 6: Commit**

```bash
git add -A
git commit -m "test(app): end-to-end flow on host and emulator; verify release permissions"
```

---

## Plan 2 complete

The app now installs from an APK, persists formulas, runs them with units and uncertainty, solves for any variable, and saves history. Plan 3 adds the catalogue packs. Plan 4 adds sharing, the species tool, the converter, the history screen, backup, and release signing.
