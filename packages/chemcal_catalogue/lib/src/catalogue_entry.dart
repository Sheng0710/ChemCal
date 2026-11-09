import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:meta/meta.dart';

@immutable
class CatalogueVariable {
  const CatalogueVariable({
    required this.symbol,
    required this.name,
    required this.unit,
    this.defaultValue,
  });

  final String symbol;
  final String name;
  final String unit;

  /// Starting value. Required for an unknown solved numerically, so the
  /// search starts near the physical answer.
  final double? defaultValue;
}

@immutable
class ExampleInput {
  const ExampleInput(this.value, this.unit);
  final double value;
  final String unit;
}

/// A worked example whose [expected] value was computed by an independent
/// Python reference implementation, not by the engine.
@immutable
class WorkedExample {
  const WorkedExample({
    required this.unknown,
    required this.inputs,
    required this.expected,
    required this.unit,
    required this.relativeTolerance,
  });

  final String unknown;
  final Map<String, ExampleInput> inputs;
  final double expected;

  /// The unit [expected] is expressed in.
  final String unit;
  final double relativeTolerance;
}

/// One built-in formula: what it computes, where it comes from, and when it
/// may be used.
@immutable
class CatalogueEntry {
  const CatalogueEntry({
    required this.id,
    required this.version,
    required this.pack,
    required this.name,
    required this.category,
    required this.description,
    required this.expression,
    required this.variables,
    required this.citation,
    required this.validity,
    required this.example,
  });

  final String id;

  /// Increases when the entry's expression or variables change, so a copy
  /// in a workspace can tell it is out of date.
  final int version;
  final String pack;
  final String name;
  final String category;
  final String description;
  final String expression;
  final List<CatalogueVariable> variables;
  final String citation;

  /// Conditions outside which the formula should not be trusted.
  final String validity;
  final WorkedExample example;

  Formula toFormula({UnitRegistry? registry}) => Formula.parse(
        name: name,
        source: expression,
        variables: [
          for (final v in variables)
            VariableSpec(
              symbol: v.symbol,
              name: v.name,
              unit: v.unit,
              defaultValue: v.defaultValue,
            ),
        ],
        registry: registry,
      );

  SolveResult solveExample({UnitRegistry? registry}) => solveFormula(
        toFormula(registry: registry),
        example.unknown,
        {
          for (final e in example.inputs.entries)
            e.key: InputValue(e.value.value, unit: e.value.unit),
        },
        registry: registry,
        outputUnit: example.unit,
      );
}

@immutable
class CataloguePack {
  const CataloguePack({
    required this.key,
    required this.title,
    required this.entries,
  });

  final String key;
  final String title;
  final List<CatalogueEntry> entries;
}
