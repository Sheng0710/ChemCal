import 'dart:math' as math;

import 'package:meta/meta.dart';

import 'brent.dart';
import 'dimension.dart';
import 'expr/ast.dart';
import 'errors.dart';
import 'expr/evaluator.dart';
import 'formula.dart';
import 'gradient.dart';
import 'isolate.dart';
import 'temperature_kind.dart';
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
    this.note,
  });

  final String unknown;

  /// The result in SI base units, with its full gradient.
  final Quantity quantity;

  /// The unit [value] and [uncertainty] are expressed in.
  final Unit unit;
  final SolveMethod method;

  /// A caveat the user should see beside the result, such as another root
  /// existing. Null when there is nothing to say.
  final String? note;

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
  checkTemperatureUnit(unknown, declaredUnit, resultUnit);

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
    checkTemperatureUnit(v.symbol, variableUnit, unit);
    known[v.symbol] = unit.toQuantity(
      input.value,
      id: thisId,
      displayUncertainty: input.uncertainty,
    );
  }

  final solver =
      _Solver(formula, unknown, known, units, declaredUnit.dimension);
  final startValue = guess ?? spec.defaultValue;
  final startSi = guess != null
      ? resultUnit.toSi(guess)
      : declaredUnit.toSi(spec.defaultValue ?? 1);

  final isolation = isolateWithInfo(formula.equation, unknown);
  // An even power discards a root. With a starting value, search near it
  // instead of returning the principal root.
  final preferNumeric =
      isolation != null && isolation.ambiguous && startValue != null;
  EvaluationError? isolationError;
  if (isolation != null && !preferNumeric) {
    Quantity? quantity;
    try {
      quantity = evaluate(isolation.expression, known, registry: units)
        ..checkFinite(unknown);
    } on EvaluationError catch (e) {
      // e.g. the cube root of a negative number via a fractional power:
      // a real solution may exist, so let the numeric solver look. If it
      // finds none, this error is the more useful one to report.
      isolationError = e;
    }
    if (quantity != null && solver.isSolution(quantity.value)) {
      return SolveResult(
        unknown: unknown,
        quantity: quantity,
        unit: resultUnit,
        method: SolveMethod.isolated,
        note: isolation.ambiguous
            ? 'Showing the principal root; another solution may exist. '
                'Enter a starting value for $unknown to look near it.'
            : null,
      );
    }
  }

  final Quantity quantity;
  try {
    quantity = solver.numeric(startSi);
  } on SolverError {
    if (isolationError != null) throw isolationError;
    rethrow;
  }
  return SolveResult(
    unknown: unknown,
    quantity: quantity,
    unit: resultUnit,
    method: SolveMethod.numeric,
  );
}

/// The numeric side of [solveFormula]: residual evaluation, the check that
/// tells a root from a pole, and the implicit-function-theorem uncertainty.
class _Solver {
  _Solver(
      this.formula, this.unknown, this.known, this.registry, this.dimension);

  final Formula formula;
  final String unknown;
  final Map<String, Quantity> known;
  final UnitRegistry registry;
  final Dimension dimension;

  Map<String, Quantity> _with(double x) =>
      {...known, unknown: Quantity.exact(x, dimension)};

  double residual(double x) {
    final vars = _with(x);
    return (evaluate(formula.equation.lhs, vars, registry: registry) -
            evaluate(formula.equation.rhs, vars, registry: registry))
        .value;
  }

  /// Sum of the magnitudes of the additive terms on both sides at [x]. A
  /// genuine root makes the two sides cancel to a tiny fraction of this; a
  /// pole or a discontinuity does not cancel at all.
  double _magnitude(double x) {
    final vars = _with(x);
    double terms(Expr e) => switch (e) {
          Binary(op: '+' || '-', :final left, :final right) =>
            terms(left) + terms(right),
          Unary(:final operand) => terms(operand),
          _ => evaluate(e, vars, registry: registry).value.abs(),
        };
    return terms(formula.equation.lhs) + terms(formula.equation.rhs);
  }

  /// Substitutes [x] back into the equation.
  bool isSolution(double x) {
    try {
      final g = residual(x);
      return g.isFinite && g.abs() <= 1e-9 * _magnitude(x);
    } on ChemCalError {
      return false;
    }
  }

  Quantity numeric(double start) {
    var sawSignChange = false;
    for (final (a, b) in bracketCandidates(residual, start)) {
      sawSignChange = true;
      final double root;
      try {
        root = brent(residual, a, b);
      } on SolverError {
        continue;
      }
      if (!_isRoot(root, a, b)) continue;
      return _withUncertainty(root);
    }
    throw SolverError(
      sawSignChange
          ? 'no solution for $unknown was found: the equation changes sign '
              'only across a discontinuity, not at a root'
          : 'no solution for $unknown was found: the equation never changes '
              'sign over the searched range',
    );
  }

  /// Accepts [root] when the residual there is negligible either against
  /// the size of the terms or against the residual at the bracket ends. At
  /// a pole the residual is enormous by both measures.
  bool _isRoot(double root, double a, double b) {
    try {
      final g = residual(root).abs();
      if (!g.isFinite) return false;
      if (g <= 1e-9 * _magnitude(root)) return true;
      final ends = [a, b].map((x) => residual(x).abs()).reduce(math.max);
      return g <= 1e-6 * ends;
    } on ChemCalError {
      return false;
    }
  }

  /// Implicit function theorem: register the unknown with u = 1 so its
  /// gradient term is exactly dg/dx.
  Quantity _withUncertainty(double root) {
    final vars = {
      ...known,
      unknown: Quantity.input(
        value: root,
        dimension: dimension,
        id: _unknownId,
        standardUncertainty: 1,
      ),
    };
    final g = evaluate(formula.equation.lhs, vars, registry: registry) -
        evaluate(formula.equation.rhs, vars, registry: registry);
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
    return Quantity(
      value: root,
      dimension: dimension,
      gradient: Gradient.fromTerms(terms),
    )..checkFinite(unknown);
  }
}
