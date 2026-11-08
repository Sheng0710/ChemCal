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
