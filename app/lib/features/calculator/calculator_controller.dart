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
