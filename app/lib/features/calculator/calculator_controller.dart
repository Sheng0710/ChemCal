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
  VariableInput({
    required this.unit,
    required this.outputUnit,
    this.valueText = '',
    this.uncertaintyText = '',
  });
  String valueText;
  String uncertaintyText;

  /// The unit [valueText] is typed in.
  String unit;

  /// The unit the result is shown in when this variable is the unknown.
  /// Kept apart from [unit] so that viewing a result in another unit never
  /// changes how the same variable's typed value is read later.
  String outputUnit;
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
        outputUnit: v.unit,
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

  String outputUnit(String symbol) => _inputs[symbol]!.outputUnit;

  /// Copies what the user typed from [previous], a controller for an
  /// earlier version of this formula, so editing a formula does not throw
  /// away the numbers on screen. Only variables whose declared unit is
  /// unchanged are copied; a changed unit may not accept the old text.
  void carryOverFrom(CalculatorController previous) {
    for (final v in doc.variables) {
      final old = previous._inputs[v.symbol];
      if (old == null) continue;
      if (previous.formula.variable(v.symbol).unit != v.unit) continue;
      _inputs[v.symbol] = VariableInput(
        unit: old.unit,
        outputUnit: old.outputUnit,
        valueText: old.valueText,
        uncertaintyText: old.uncertaintyText,
      );
    }
    if (_inputs.containsKey(previous._unknown)) _unknown = previous._unknown;
    _changed();
  }

  void setOutputUnit(String symbol, String unit) {
    _inputs[symbol]!.outputUnit = unit;
    _changed();
  }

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

  /// A number typed in the unknown's own row is read in that row's input
  /// unit; the solver wants a starting guess in the output unit.
  double? _guessInOutputUnit(VariableInput target) {
    final typed = parseUserNumber(target.valueText);
    if (typed == null) return null;
    try {
      final si = registry.parse(target.unit).toSi(typed);
      return registry.parse(target.outputUnit).fromSi(si);
    } on ChemCalError {
      return null;
    }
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
      for (final text in [input.valueText, input.uncertaintyText]) {
        if (isAmbiguousNumber(text)) {
          _state = CalcError(
            '${v.symbol}: "${text.trim()}" is ambiguous; write it without the '
            'comma for thousands, or with a point for decimals',
          );
          return;
        }
      }
      final value = parseUserNumber(input.valueText);
      var uncertainty = 0.0;
      if (input.uncertaintyText.trim().isNotEmpty) {
        final parsed = parseUserNumber(input.uncertaintyText);
        if (parsed == null) {
          missing.add(v.symbol);
          continue;
        }
        if (parsed < 0) {
          _state = CalcError(
            'the uncertainty of ${v.symbol} cannot be negative',
          );
          return;
        }
        uncertainty = parsed;
      }
      if (value == null) {
        missing.add(v.symbol);
        continue;
      }
      values[v.symbol] = InputValue(
        value,
        uncertainty: uncertainty,
        unit: input.unit,
      );
    }
    if (missing.isNotEmpty) {
      _state = CalcIncomplete(missing);
      return;
    }
    final target = _inputs[_unknown]!;
    try {
      _state = CalcResult(
        solveFormula(
          formula,
          _unknown,
          values,
          registry: registry,
          outputUnit: target.outputUnit,
          guess: _guessInOutputUnit(target),
        ),
      );
      _lastInputs = Map.unmodifiable(values);
    } on ChemCalError catch (e) {
      _state = CalcError(e.message);
    } on Object catch (e, s) {
      // Recompute runs on every keystroke. An unexpected engine fault
      // becomes a message on screen, never an exception out of a text field.
      debugPrint('Unexpected calculation error: $e\n$s');
      _state = const CalcError(
        'this calculation could not be done; check the values and units',
      );
    }
  }
}
