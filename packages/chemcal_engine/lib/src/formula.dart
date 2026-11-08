import 'package:meta/meta.dart';

import 'constants.dart';
import 'dimension.dart';
import 'errors.dart';
import 'expr/ast.dart';
import 'expr/evaluator.dart';
import 'expr/parser.dart';
import 'temperature_kind.dart';
import 'unit.dart';
import 'unit_registry.dart';

/// One variable of a formula, with the unit it is entered and shown in.
@immutable
class VariableSpec {
  const VariableSpec({
    required this.symbol,
    this.name = '',
    required this.unit,
    this.defaultValue,
    this.defaultUncertainty = 0,
  });

  final String symbol;
  final String name;

  /// Unit expression text, e.g. `kg/m3`. Parsed by [UnitRegistry].
  final String unit;
  final double? defaultValue;
  final double defaultUncertainty;
}

/// A validated, reusable formula: `lhs = rhs` plus its variables.
@immutable
class Formula {
  const Formula._({
    required this.name,
    required this.source,
    required this.equation,
    required this.variables,
  });

  /// Parses and validates a formula, reporting the first problem found.
  factory Formula.parse({
    required String name,
    required String source,
    required List<VariableSpec> variables,
    UnitRegistry? registry,
  }) {
    final units = registry ?? UnitRegistry.standard();
    final equation = parseEquation(source);

    final declared = <String>{};
    for (final v in variables) {
      if (!declared.add(v.symbol)) {
        throw FormulaSyntaxError(
            'the variable "${v.symbol}" is declared twice');
      }
    }

    final used = equation.identifiers;
    for (final identifier in used) {
      if (!declared.contains(identifier) &&
          !physicalConstants.containsKey(identifier)) {
        throw FormulaSyntaxError(
          'the formula uses "$identifier", which is neither a declared '
          'variable nor a known constant',
        );
      }
    }
    for (final symbol in declared) {
      if (!used.contains(symbol)) {
        throw FormulaSyntaxError(
          'the variable "$symbol" is declared but never used in the formula',
        );
      }
    }

    final variableUnits = <String, Unit>{
      for (final v in variables) v.symbol: units.parse(v.unit),
    };
    final dimensions = <String, Dimension>{
      for (final e in variableUnits.entries) e.key: e.value.dimension,
    };
    final left = inferDimension(equation.lhs, dimensions, registry: units);
    final right = inferDimension(equation.rhs, dimensions, registry: units);
    if (left != right) {
      throw DimensionError(
        'the left side has dimension ${left.symbolic} but the right side has '
        'dimension ${right.symbolic}',
      );
    }
    checkTemperatureKinds(equation, variableUnits, units);

    return Formula._(
      name: name,
      source: source,
      equation: equation,
      variables: List.unmodifiable(variables),
    );
  }

  final String name;
  final String source;
  final Equation equation;
  final List<VariableSpec> variables;

  List<String> get symbols => [for (final v in variables) v.symbol];

  VariableSpec variable(String symbol) {
    for (final v in variables) {
      if (v.symbol == symbol) return v;
    }
    throw EvaluationError('the formula has no variable "$symbol"');
  }

  Unit unitOf(String symbol, UnitRegistry registry) =>
      registry.parse(variable(symbol).unit);
}
