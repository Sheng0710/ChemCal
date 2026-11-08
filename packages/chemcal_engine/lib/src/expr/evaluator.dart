import '../chemical_formula.dart';
import '../constants.dart';
import '../dimension.dart';
import '../element_table.dart';
import '../errors.dart';
import '../molar_mass.dart';
import '../quantity.dart';
import '../quantity_math.dart';
import '../unit.dart';
import '../unit_registry.dart';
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

/// Functions that convert between a quantity and the plain number it has in
/// a named unit. They let a correlation published in °C, mmHg or psi be
/// written exactly as published, e.g. Antoine:
/// `log10(inUnit(P, "mmHg")) = A - B / (C + inUnit(T, "°C"))`.
const Set<String> _unitFunctions = {'inUnit', 'fromUnit'};

/// Every function name the expression language accepts.
final Set<String> knownFunctions = {
  ..._unaryFunctions.keys,
  'min',
  'max',
  ..._chemistryFunctions,
  ..._unitFunctions,
};

final UnitRegistry _standardUnits = UnitRegistry.standard();

/// Evaluates [expr] with [variables] given in SI base units.
///
/// A variable shadows a constant of the same name. [registry] resolves the
/// unit names used by `inUnit` and `fromUnit`.
Quantity evaluate(
  Expr expr,
  Map<String, Quantity> variables, {
  UnitRegistry? registry,
}) =>
    _Evaluator(variables, registry ?? _standardUnits).eval(expr);

class _Evaluator {
  _Evaluator(this.variables, this.registry);

  final Map<String, Quantity> variables;
  final UnitRegistry registry;

  Quantity eval(Expr expr) {
    switch (expr) {
      case NumberLit(:final value):
        return Quantity.exact(value);
      case StringLit(:final value):
        throw EvaluationError(
          'the text "$value" can only be used as a chemical formula or unit '
          'name, inside MW, massFrac, atomCount, inUnit or fromUnit',
        );
      case VarRef(:final name):
        final variable = variables[name];
        if (variable != null) return variable;
        final constant = physicalConstants[name];
        if (constant != null) return constant.value;
        throw EvaluationError('unknown variable or constant "$name"');
      case Unary(:final operand):
        return -eval(operand);
      case Binary(:final op, :final left, :final right):
        final a = eval(left);
        final b = eval(right);
        return switch (op) {
          '+' => a + b,
          '-' => a - b,
          '*' => a * b,
          '/' => a / b,
          '^' => a.powQuantity(b),
          _ => throw EvaluationError('unknown operator "$op"'),
        };
      case Call(:final name, :final args):
        return _call(name, args);
    }
  }

  Quantity _call(String name, List<Expr> args) {
    final unary = _unaryFunctions[name];
    if (unary != null) {
      _arity(name, args, 1);
      return unary(eval(args[0]));
    }
    switch (name) {
      case 'min' || 'max':
        _arity(name, args, 2);
        final a = eval(args[0]);
        final b = eval(args[1]);
        return name == 'min' ? qMin(a, b) : qMax(a, b);
      case 'MW':
        _arity(name, args, 1);
        return molarMass(_formulaArg(name, args[0]));
      case 'massFrac':
        _arity(name, args, 2);
        final formula = _formulaArg(name, args[0]);
        final symbol = _elementArg(name, args[1]);
        return Quantity.exact(massFractions(formula)[symbol] ?? 0);
      case 'atomCount':
        _arity(name, args, 2);
        final formula = _formulaArg(name, args[0]);
        final symbol = _elementArg(name, args[1]);
        return Quantity.exact(formula.atomCount(symbol).toDouble());
      case 'inUnit':
        _arity(name, args, 2);
        final q = eval(args[0]);
        final unit = _unitArg(name, args[1], registry);
        if (q.dimension != unit.dimension) {
          throw DimensionError(
            'inUnit cannot express a quantity of dimension '
            '${q.dimension.symbolic} in ${unit.symbol}',
          );
        }
        return Quantity(
          value: unit.fromSi(q.value),
          dimension: Dimension.dimensionless,
          gradient: q.gradient.chain(1 / unit.factor),
        )..checkFinite('inUnit');
      case 'fromUnit':
        _arity(name, args, 2);
        final x = eval(args[0]);
        final unit = _unitArg(name, args[1], registry);
        if (!x.dimension.isDimensionless) {
          throw DimensionError(
            'fromUnit needs a plain number, but its argument has dimension '
            '${x.dimension.symbolic}',
          );
        }
        return Quantity(
          value: unit.toSi(x.value),
          dimension: unit.dimension,
          gradient: x.gradient.chain(unit.factor),
        )..checkFinite('fromUnit');
      case 'log':
        throw const EvaluationError(
          '"log" is ambiguous: use ln for the natural logarithm or log10 for '
          'base 10',
        );
    }
    throw EvaluationError('unknown function "$name"');
  }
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

/// An element symbol argument. An unknown symbol is an error rather than a
/// silent zero; a real element absent from the formula is a genuine zero.
String _elementArg(String function, Expr arg) {
  final symbol = _textArg(function, arg);
  elementBySymbol(symbol);
  return symbol;
}

Unit _unitArg(String function, Expr arg, UnitRegistry registry) {
  if (arg is! StringLit) {
    throw EvaluationError(
      '$function needs a quoted unit name, such as $function(T, "°C")',
    );
  }
  return registry.parse(arg.value);
}

/// Infers the dimension of [expr] from variable dimensions alone, without
/// evaluating anything. Used to validate a formula when it is authored,
/// where sample values could hit a zero divisor or a domain edge.
Dimension inferDimension(
  Expr expr,
  Map<String, Dimension> variables, {
  UnitRegistry? registry,
}) {
  final units = registry ?? _standardUnits;
  Dimension infer(Expr e) {
    switch (e) {
      case NumberLit():
        return Dimension.dimensionless;
      case StringLit(:final value):
        throw EvaluationError(
          'the text "$value" can only be used inside MW, massFrac, atomCount, '
          'inUnit or fromUnit',
        );
      case VarRef(:final name):
        final variable = variables[name];
        if (variable != null) return variable;
        final constant = physicalConstants[name];
        if (constant != null) return constant.value.dimension;
        throw EvaluationError('unknown variable or constant "$name"');
      case Unary(:final operand):
        return infer(operand);
      case Binary(:final op, :final left, :final right):
        final a = infer(left);
        final b = infer(right);
        switch (op) {
          case '+' || '-':
            if (a != b) {
              throw DimensionError(
                'cannot ${op == '+' ? 'add' : 'subtract'} ${b.symbolic} '
                '${op == '+' ? 'to' : 'from'} ${a.symbolic} in '
                '${e.toSource()}',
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
                'the exponent in ${e.toSource()} must be dimensionless, but '
                'it has dimension ${b.symbolic}',
              );
            }
            if (a.isDimensionless) return a;
            final exponent = _constantValue(right);
            if (exponent == null) {
              throw DimensionError(
                'in ${e.toSource()}, a quantity with dimension ${a.symbolic} '
                'can only be raised to a fixed number',
              );
            }
            return a.pow(exponent);
        }
        throw EvaluationError('unknown operator "$op"');
      case Call(:final name, :final args):
        switch (name) {
          case 'MW':
            _arity(name, args, 1);
            _formulaArg(name, args[0]);
            return molarMassDimension;
          case 'massFrac' || 'atomCount':
            _arity(name, args, 2);
            _formulaArg(name, args[0]);
            _elementArg(name, args[1]);
            return Dimension.dimensionless;
          case 'inUnit':
            _arity(name, args, 2);
            final q = infer(args[0]);
            final unit = _unitArg(name, args[1], units);
            if (q != unit.dimension) {
              throw DimensionError(
                'inUnit cannot express a quantity of dimension ${q.symbolic} '
                'in ${unit.symbol}',
              );
            }
            return Dimension.dimensionless;
          case 'fromUnit':
            _arity(name, args, 2);
            final x = infer(args[0]);
            final unit = _unitArg(name, args[1], units);
            if (!x.isDimensionless) {
              throw DimensionError(
                'fromUnit needs a plain number, but its argument has '
                'dimension ${x.symbolic}',
              );
            }
            return unit.dimension;
          case 'min' || 'max':
            _arity(name, args, 2);
            final a = infer(args[0]);
            final b = infer(args[1]);
            if (a != b) {
              throw DimensionError(
                'the arguments of $name must share a dimension, got '
                '${a.symbolic} and ${b.symbolic}',
              );
            }
            return a;
          case 'log':
            throw const EvaluationError(
              '"log" is ambiguous: use ln for the natural logarithm or log10 '
              'for base 10',
            );
        }
        if (!_unaryFunctions.containsKey(name)) {
          throw EvaluationError('unknown function "$name"');
        }
        _arity(name, args, 1);
        final arg = infer(args[0]);
        if (name == 'sqrt') return arg.pow(0.5);
        if (name == 'abs') return arg;
        if (!arg.isDimensionless) {
          throw DimensionError(
            'the argument of $name must be dimensionless, but it has '
            'dimension ${arg.symbolic}',
          );
        }
        return Dimension.dimensionless;
    }
  }

  return infer(expr);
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
