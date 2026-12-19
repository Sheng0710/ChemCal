import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:flutter/foundation.dart';

import '../../core/formula_doc.dart';
import '../../core/numbers.dart';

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
      _variables = [...?initial?.variables],
      _initial = initial {
    _validate();
  }

  final UnitRegistry _registry;
  final String _id;
  final String? _catalogueId;
  final int? _catalogueVersion;
  final bool isEditing;
  final FormulaDoc? _initial;

  /// Variables that dropped out of the expression while it was being
  /// edited, kept so that retyping a symbol restores its unit, default and
  /// description instead of resetting them.
  final Map<String, VariableDoc> _removed = {};

  /// Problems with individual fields, keyed `default-<symbol>` and
  /// `uncertainty-<symbol>`. Any entry blocks saving.
  final Map<String, String> _fieldErrors = {};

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

  void updateVariable(
    String symbol,
    VariableDoc Function(VariableDoc) change,
  ) => _update(() => _replaceVariable(symbol, change));

  /// Sets a variable's default from the text in its field. Empty means no
  /// default; anything that does not parse is reported on the field and
  /// blocks saving, rather than being dropped silently.
  void setDefaultValueText(String symbol, String text) => _update(() {
    final key = 'default-$symbol';
    final (value, error) = _parseField(symbol, 'default', text);
    _setFieldError(key, error);
    if (error == null) {
      _replaceVariable(symbol, (v) => v.copyWith(defaultValue: () => value));
    }
  });

  /// Sets a variable's default standard uncertainty from its field text.
  void setDefaultUncertaintyText(String symbol, String text) => _update(() {
    final key = 'uncertainty-$symbol';
    var (value, error) = _parseField(symbol, 'default uncertainty', text);
    if (error == null && value != null && value < 0) {
      error = '$symbol default uncertainty cannot be negative';
    }
    _setFieldError(key, error);
    if (error == null) {
      _replaceVariable(
        symbol,
        (v) => v.copyWith(defaultUncertainty: value ?? 0),
      );
    }
  });

  String? fieldError(String key) => _fieldErrors[key];

  /// True when the draft differs from what the editor was opened with, so
  /// leaving should ask first.
  bool get isDirty {
    final initial = _initial;
    if (initial == null) {
      return _name.trim().isNotEmpty ||
          _category.trim().isNotEmpty ||
          _expression.trim().isNotEmpty;
    }
    return _draft() != initial || _fieldErrors.isNotEmpty;
  }

  (double?, String?) _parseField(String symbol, String what, String text) {
    if (text.trim().isEmpty) return (null, null);
    if (isAmbiguousNumber(text)) {
      return (
        null,
        '$symbol $what "${text.trim()}" is ambiguous; write it without the '
            'comma for thousands, or with a point for decimals',
      );
    }
    final value = parseUserNumber(text);
    if (value == null) return (null, '$symbol $what is not a number');
    return (value, null);
  }

  void _setFieldError(String key, String? error) {
    if (error == null) {
      _fieldErrors.remove(key);
    } else {
      _fieldErrors[key] = error;
    }
  }

  void _replaceVariable(
    String symbol,
    VariableDoc Function(VariableDoc) change,
  ) {
    _variables = [
      for (final v in _variables) v.symbol == symbol ? change(v) : v,
    ];
  }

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
    } on Object {
      // Half-typed or hostile text: leave the rows as they are.
      return;
    }
    final existing = {..._removed, for (final v in _variables) v.symbol: v};
    final seen = <String>[];
    for (var i = 0; i < tokens.length; i++) {
      final t = tokens[i];
      if (t.kind != TokenKind.identifier) continue;
      final isCall =
          i + 1 < tokens.length && tokens[i + 1].kind == TokenKind.lparen;
      if (isCall || seen.contains(t.text)) continue;
      if (physicalConstants.containsKey(t.text) &&
          !existing.containsKey(t.text)) {
        continue;
      }
      seen.add(t.text);
    }
    for (final v in _variables) {
      if (!seen.contains(v.symbol)) _removed[v.symbol] = v;
    }
    for (final symbol in seen) {
      _removed.remove(symbol);
    }
    // A field error belongs to a row; a row that is gone takes it along.
    _fieldErrors.removeWhere(
      (key, _) => !seen.contains(key.substring(key.indexOf('-') + 1)),
    );
    _variables = [
      for (final symbol in seen)
        existing[symbol] ?? VariableDoc(symbol: symbol, unit: '1'),
    ];
  }

  void _validate() {
    if (_fieldErrors.isNotEmpty) {
      _problem = _fieldErrors.values.first;
      return;
    }
    if (_expression.trim().isEmpty) {
      _problem = 'Write the formula, for example  Re = rho * v * D / mu';
      return;
    }
    try {
      _draft().toEngine(registry: _registry);
    } on ChemCalError catch (e) {
      _problem = e.message;
      return;
    } on Object catch (e) {
      // Validation runs on every keystroke; an unexpected engine fault
      // blocks saving with a message instead of breaking the editor.
      debugPrint('Unexpected validation error: $e');
      _problem = 'This formula cannot be checked; simplify it and try again';
      return;
    }
    _problem = _name.trim().isEmpty ? 'Give the formula a name' : null;
  }
}
