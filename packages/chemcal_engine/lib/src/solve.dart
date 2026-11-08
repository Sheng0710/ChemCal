import 'package:meta/meta.dart';

import 'brent.dart';
import 'errors.dart';
import 'expr/evaluator.dart';
import 'formula.dart';
import 'gradient.dart';
import 'isolate.dart';
import 'quantity.dart';
import 'unit.dart';
import 'unit_registry.dart';

/// A value entered by the user, in [unit] or the variable's own unit.
@immutable
class InputValue {
  const InputValue(this.value, {this.uncertainty = 0, this.unit});
  final double value;
  final double uncertainty;
  final String? unit;
}

enum SolveMethod { isolated, numeric }

@immutable
class SolveResult {
  const SolveResult({
    required this.unknown,
    required this.quantity,
    required this.unit,
    required this.method,
  });

  final String unknown;

  /// The result in SI base units, with its full gradient.
  final Quantity quantity;

  /// The unit [value] and [uncertainty] are expressed in.
  final Unit unit;
  final SolveMethod method;

  double get value => unit.fromSi(quantity.value);

  /// Standard uncertainty in [unit]. Only the factor applies; an affine
  /// offset never changes the width of an interval.
  double get uncertainty => quantity.standardUncertainty / unit.factor.abs();
}

/// The solver's unknown uses gradient id 0. User inputs use 1..n, element
/// atomic weights use negative ids.
const int _unknownId = 0;

SolveResult solveFormula(
  Formula formula,
  String unknown,
  Map<String, InputValue> inputs, {
  UnitRegistry? registry,
  String? outputUnit,
  double? guess,
}) {
  final units = registry ?? UnitRegistry.standard();
  final spec = formula.variable(unknown);
  final declaredUnit = units.parse(spec.unit);
  final resultUnit =
      outputUnit == null ? declaredUnit : units.parse(outputUnit);
  if (resultUnit.dimension != declaredUnit.dimension) {
    throw DimensionError(
      'the output unit ${resultUnit.symbol} does not match $unknown, which '
      'is measured in ${declaredUnit.symbol}',
    );
  }

  final known = <String, Quantity>{};
  var id = 1;
  for (final v in formula.variables) {
    final thisId = id++;
    if (v.symbol == unknown) continue;
    final input = inputs[v.symbol];
    if (input == null) {
      throw EvaluationError('no value was given for "${v.symbol}"');
    }
    final variableUnit = units.parse(v.unit);
    final unit = input.unit == null ? variableUnit : units.parse(input.unit!);
    if (unit.dimension != variableUnit.dimension) {
      throw DimensionError(
        '${v.symbol} needs a unit like ${variableUnit.symbol}, but '
        '${unit.symbol} measures something else',
      );
    }
    known[v.symbol] = unit.toQuantity(
      input.value,
      id: thisId,
      displayUncertainty: input.uncertainty,
    );
  }

  final explicit = isolate(formula.equation, unknown);
  if (explicit != null) {
    final quantity = evaluate(explicit, known)..checkFinite(unknown);
    if (quantity.dimension != declaredUnit.dimension) {
      throw DimensionError(
        'the solved $unknown has dimension ${quantity.dimension.symbolic}, '
        'expected ${declaredUnit.dimension.symbolic}',
      );
    }
    return SolveResult(
      unknown: unknown,
      quantity: quantity,
      unit: resultUnit,
      method: SolveMethod.isolated,
    );
  }

  final dimension = declaredUnit.dimension;
  double residual(double x) {
    final vars = {...known, unknown: Quantity.exact(x, dimension)};
    final g = evaluate(formula.equation.lhs, vars) -
        evaluate(formula.equation.rhs, vars);
    return g.value;
  }

  final start = guess != null
      ? resultUnit.toSi(guess)
      : declaredUnit.toSi(spec.defaultValue ?? 1);
  final (a, b) = findBracket(residual, start);
  final root = brent(residual, a, b);

  // Implicit function theorem: register the unknown with u = 1 so its
  // term is dg/dx exactly.
  final vars = {
    ...known,
    unknown: Quantity.input(
      value: root,
      dimension: dimension,
      id: _unknownId,
      standardUncertainty: 1,
    ),
  };
  final g = evaluate(formula.equation.lhs, vars) -
      evaluate(formula.equation.rhs, vars);
  final dgdx = g.gradient.terms[_unknownId] ?? 0;
  if (dgdx == 0 || !dgdx.isFinite) {
    throw SolverError(
      'the solution for $unknown is not unique: the equation is flat there',
    );
  }
  final terms = <int, double>{
    for (final e in g.gradient.terms.entries)
      if (e.key != _unknownId) e.key: -e.value / dgdx,
  };
  final quantity = Quantity(
    value: root,
    dimension: dimension,
    gradient: Gradient.fromTerms(terms),
  )..checkFinite(unknown);

  return SolveResult(
    unknown: unknown,
    quantity: quantity,
    unit: resultUnit,
    method: SolveMethod.numeric,
  );
}
