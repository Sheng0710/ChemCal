import 'dimension.dart';
import 'errors.dart';
import 'expr/ast.dart';
import 'expr/evaluator.dart';
import 'unit.dart';
import 'unit_registry.dart';

/// Whether a temperature-valued expression is a position on a temperature
/// scale or a distance between two positions.
///
/// Internally every temperature is kelvin, so the arithmetic is always
/// right; what can go wrong is the *display*. A difference shown in °C gains
/// 273.15, and an absolute temperature entered as Δ°C loses it. Tracking the
/// kind lets the engine refuse those mixes instead of printing a plausible
/// wrong number.
enum TemperatureKind { absolute, difference, unknown }

/// The kind a variable declared in [unit] has. A delta unit is a
/// difference; any other temperature unit, including plain K, is treated as
/// absolute, so a difference must be declared in ΔK, Δ°C or Δ°F.
TemperatureKind kindOfUnit(Unit unit) {
  if (unit.dimension != Dimension.temperature) return TemperatureKind.unknown;
  return unit.isDelta ? TemperatureKind.difference : TemperatureKind.absolute;
}

/// Throws [DimensionError] when [unit] would show or read a value of the
/// wrong temperature kind for [symbol], declared in [declared].
void checkTemperatureUnit(String symbol, Unit declared, Unit used) {
  final kind = kindOfUnit(declared);
  if (kind == TemperatureKind.difference && used.isAffine) {
    throw DimensionError(
      '$symbol is a temperature difference, so it cannot be given in '
      '${used.symbol}, which measures a temperature; use Δ${used.symbol} or K',
    );
  }
  if (kind == TemperatureKind.absolute && used.isDelta) {
    throw DimensionError(
      '$symbol is a temperature, not a temperature difference, so it cannot '
      'be given in ${used.symbol}; use ${used.symbol.replaceFirst('Δ', '')}',
    );
  }
}

/// Checks that [equation] never mixes absolute temperatures with
/// temperature differences in a way that has no meaning:
///
/// - absolute − absolute is a difference;
/// - absolute ± difference is absolute;
/// - difference ± difference is a difference;
/// - difference − absolute is an error;
/// - absolute + absolute is left undecided, because `(T1 + T2) / 2` is a
///   legitimate mean temperature;
/// - one side absolute and the other a difference is an error.
void checkTemperatureKinds(
  Equation equation,
  Map<String, Unit> variableUnits,
  UnitRegistry registry,
) {
  final dimensions = {
    for (final e in variableUnits.entries) e.key: e.value.dimension,
  };
  final memo = Map<Expr, TemperatureKind>.identity();

  bool isTemperature(Expr e) =>
      inferDimension(e, dimensions, registry: registry) ==
      Dimension.temperature;

  TemperatureKind kindOf(Expr e) {
    final cached = memo[e];
    if (cached != null) return cached;
    if (e is StringLit) return TemperatureKind.unknown;
    final kind = isTemperature(e)
        ? _kind(e, kindOf, variableUnits, registry, isTemperature)
        : TemperatureKind.unknown;
    memo[e] = kind;
    return kind;
  }

  void visit(Expr e) {
    kindOf(e);
    switch (e) {
      case Unary(:final operand):
        visit(operand);
      case Binary(:final left, :final right):
        visit(left);
        visit(right);
      case Call(:final args):
        args.forEach(visit);
      default:
        break;
    }
  }

  visit(equation.lhs);
  visit(equation.rhs);

  final left = kindOf(equation.lhs);
  final right = kindOf(equation.rhs);
  if ((left == TemperatureKind.absolute &&
          right == TemperatureKind.difference) ||
      (left == TemperatureKind.difference &&
          right == TemperatureKind.absolute)) {
    final which = left == TemperatureKind.absolute ? 'left' : 'right';
    throw DimensionError(
      'the $which side of the equation is a temperature but the other side is '
      'a temperature difference; declare differences in ΔK, Δ°C or Δ°F',
    );
  }
}

TemperatureKind _kind(
  Expr e,
  TemperatureKind Function(Expr) kindOf,
  Map<String, Unit> variableUnits,
  UnitRegistry registry,
  bool Function(Expr) isTemperature,
) {
  const abs = TemperatureKind.absolute;
  const diff = TemperatureKind.difference;
  const unknown = TemperatureKind.unknown;

  switch (e) {
    case VarRef(:final name):
      final unit = variableUnits[name];
      return unit == null ? unknown : kindOfUnit(unit);
    case Unary(:final operand):
      return kindOf(operand) == diff ? diff : unknown;
    case Binary(:final op, :final left, :final right):
      if (op == '+' || op == '-') {
        final a = kindOf(left);
        final b = kindOf(right);
        if (op == '+') {
          if ((a == abs && b == diff) || (a == diff && b == abs)) return abs;
          if (a == diff && b == diff) return diff;
          return unknown;
        }
        if (a == abs && b == abs) return diff;
        if (a == abs && b == diff) return abs;
        if (a == diff && b == diff) return diff;
        if (a == diff && b == abs) {
          throw DimensionError(
            'cannot subtract a temperature from a temperature difference in '
            '${e.toSource()}',
          );
        }
        return unknown;
      }
      if (op == '*' || op == '/') {
        // Scaling a difference keeps it a difference; scaling an absolute
        // temperature (as in a mean) leaves the kind undecided.
        final temperatureSide = isTemperature(left) ? left : right;
        return kindOf(temperatureSide) == diff ? diff : unknown;
      }
      return unknown;
    case Call(:final name, :final args):
      switch (name) {
        case 'abs':
          return kindOf(args[0]) == diff ? diff : unknown;
        case 'min' || 'max':
          final a = kindOf(args[0]);
          return a == kindOf(args[1]) ? a : unknown;
        case 'fromUnit':
          final arg = args[1];
          if (arg is StringLit) return kindOfUnit(registry.parse(arg.value));
          return unknown;
      }
      return unknown;
    default:
      return unknown;
  }
}
