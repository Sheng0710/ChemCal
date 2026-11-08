import '../chemical_formula.dart';
import '../constants.dart';
import '../dimension.dart';
import '../errors.dart';
import '../molar_mass.dart';
import '../quantity.dart';
import '../quantity_math.dart';
import 'ast.dart';

typedef _Unary = Quantity Function(Quantity);

const Map<String, _Unary> _unaryFunctions = {
  'sqrt': qSqrt,
  'exp': qExp,
  'ln': qLn,
  'log10': qLog10,
  'abs': qAbs,
  'sin': qSin,
  'cos': qCos,
  'tan': qTan,
  'asin': qAsin,
  'acos': qAcos,
  'atan': qAtan,
  'sinh': qSinh,
  'cosh': qCosh,
  'tanh': qTanh,
  'floor': qFloor,
  'ceil': qCeil,
  'round': qRound,
};

const Set<String> _chemistryFunctions = {'MW', 'massFrac', 'atomCount'};

/// Every function name the expression language accepts.
final Set<String> knownFunctions = {
  ..._unaryFunctions.keys,
  'min',
  'max',
  ..._chemistryFunctions,
};

/// Evaluates [expr] with [variables] given in SI base units.
///
/// A variable shadows a constant of the same name.
Quantity evaluate(Expr expr, Map<String, Quantity> variables) {
  switch (expr) {
    case NumberLit(:final value):
      return Quantity.exact(value);
    case StringLit(:final value):
      throw EvaluationError(
        'the text "$value" can only be used as a chemical formula, inside '
        'MW, massFrac or atomCount',
      );
    case VarRef(:final name):
      final variable = variables[name];
      if (variable != null) return variable;
      final constant = physicalConstants[name];
      if (constant != null) return constant.value;
      throw EvaluationError('unknown variable or constant "$name"');
    case Unary(:final operand):
      return -evaluate(operand, variables);
    case Binary(:final op, :final left, :final right):
      final a = evaluate(left, variables);
      final b = evaluate(right, variables);
      return switch (op) {
        '+' => a + b,
        '-' => a - b,
        '*' => a * b,
        '/' => a / b,
        '^' => a.powQuantity(b),
        _ => throw EvaluationError('unknown operator "$op"'),
      };
    case Call(:final name, :final args):
      return _call(name, args, variables);
  }
}

Quantity _call(String name, List<Expr> args, Map<String, Quantity> variables) {
  final unary = _unaryFunctions[name];
  if (unary != null) {
    _arity(name, args, 1);
    return unary(evaluate(args[0], variables));
  }
  switch (name) {
    case 'min' || 'max':
      _arity(name, args, 2);
      final a = evaluate(args[0], variables);
      final b = evaluate(args[1], variables);
      return name == 'min' ? qMin(a, b) : qMax(a, b);
    case 'MW':
      _arity(name, args, 1);
      return molarMass(_formulaArg(name, args[0]));
    case 'massFrac':
      _arity(name, args, 2);
      final formula = _formulaArg(name, args[0]);
      final symbol = _textArg(name, args[1]);
      return Quantity.exact(massFractions(formula)[symbol] ?? 0);
    case 'atomCount':
      _arity(name, args, 2);
      final formula = _formulaArg(name, args[0]);
      final symbol = _textArg(name, args[1]);
      return Quantity.exact(formula.atomCount(symbol).toDouble());
    case 'log':
      throw const EvaluationError(
        '"log" is ambiguous: use ln for the natural logarithm or log10 for '
        'base 10',
      );
  }
  throw EvaluationError('unknown function "$name"');
}

void _arity(String name, List<Expr> args, int expected) {
  if (args.length != expected) {
    throw EvaluationError(
      '$name takes $expected argument${expected == 1 ? '' : 's'}, '
      'but ${args.length} were given',
    );
  }
}

String _textArg(String function, Expr arg) {
  if (arg is StringLit) return arg.value;
  throw EvaluationError(
    '$function needs a quoted chemical formula or element, such as '
    '$function("H2O")',
  );
}

ChemicalFormula _formulaArg(String function, Expr arg) =>
    ChemicalFormula.parse(_textArg(function, arg));

/// Infers the dimension of [expr] from variable dimensions alone, without
/// evaluating anything. Used to validate a formula when it is authored,
/// where sample values could hit a zero divisor or a domain edge.
Dimension inferDimension(Expr expr, Map<String, Dimension> variables) {
  switch (expr) {
    case NumberLit():
      return Dimension.dimensionless;
    case StringLit(:final value):
      throw EvaluationError(
        'the text "$value" can only be used inside MW, massFrac or atomCount',
      );
    case VarRef(:final name):
      final variable = variables[name];
      if (variable != null) return variable;
      final constant = physicalConstants[name];
      if (constant != null) return constant.value.dimension;
      throw EvaluationError('unknown variable or constant "$name"');
    case Unary(:final operand):
      return inferDimension(operand, variables);
    case Binary(:final op, :final left, :final right):
      final a = inferDimension(left, variables);
      final b = inferDimension(right, variables);
      switch (op) {
        case '+' || '-':
          if (a != b) {
            throw DimensionError(
              'cannot ${op == '+' ? 'add' : 'subtract'} ${b.symbolic} '
              '${op == '+' ? 'to' : 'from'} ${a.symbolic} in '
              '${expr.toSource()}',
            );
          }
          return a;
        case '*':
          return a * b;
        case '/':
          return a / b;
        case '^':
          if (!b.isDimensionless) {
            throw DimensionError(
              'the exponent in ${expr.toSource()} must be dimensionless, but '
              'it has dimension ${b.symbolic}',
            );
          }
          if (a.isDimensionless) return a;
          final exponent = _constantValue(right);
          if (exponent == null) {
            throw DimensionError(
              'in ${expr.toSource()}, a quantity with dimension ${a.symbolic} '
              'can only be raised to a fixed number',
            );
          }
          return a.pow(exponent);
      }
      throw EvaluationError('unknown operator "$op"');
    case Call(:final name, :final args):
      if (name == 'MW') return molarMassDimension;
      if (name == 'massFrac' || name == 'atomCount') {
        return Dimension.dimensionless;
      }
      if (name == 'min' || name == 'max') {
        _arity(name, args, 2);
        final a = inferDimension(args[0], variables);
        final b = inferDimension(args[1], variables);
        if (a != b) {
          throw DimensionError(
            'the arguments of $name must share a dimension, got '
            '${a.symbolic} and ${b.symbolic}',
          );
        }
        return a;
      }
      if (!_unaryFunctions.containsKey(name)) {
        if (name == 'log') _call(name, args, const {});
        throw EvaluationError('unknown function "$name"');
      }
      _arity(name, args, 1);
      final arg = inferDimension(args[0], variables);
      if (name == 'sqrt') return arg.pow(0.5);
      if (name == 'abs') return arg;
      if (!arg.isDimensionless) {
        throw DimensionError(
          'the argument of $name must be dimensionless, but it has dimension '
          '${arg.symbolic}',
        );
      }
      return Dimension.dimensionless;
  }
}

/// Folds a subtree made only of literals and the constants pi and e.
/// Returns null when the subtree depends on anything else.
double? _constantValue(Expr expr) {
  try {
    if (expr.identifiers.any((n) => n != 'pi' && n != 'e')) return null;
    if (expr.size > 64) return null;
    final value = evaluate(expr, const {});
    if (!value.dimension.isDimensionless) return null;
    return value.value;
  } on ChemCalError {
    return null;
  }
}
