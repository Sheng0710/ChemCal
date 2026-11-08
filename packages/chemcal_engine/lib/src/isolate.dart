import 'package:meta/meta.dart';

import 'expr/ast.dart';

/// An explicit expression for an unknown, plus whether the rearrangement
/// discarded another root on the way.
@immutable
class Isolation {
  const Isolation(this.expression, {required this.ambiguous});

  final Expr expression;

  /// True when the path passed through an even power, whose inverse keeps
  /// only the principal (non-negative) root. The other root may be the one
  /// the user wants.
  final bool ambiguous;
}

/// Rearranges `lhs = rhs` to give [unknown] explicitly, or returns null.
///
/// Works when [unknown] appears exactly once and every operation between
/// it and the equals sign has an inverse. Powers return the principal
/// root. The caller must substitute the answer back: inverting `sqrt` by
/// squaring, for instance, also "solves" `sqrt(x) = -2`, which has no real
/// solution. Anything this cannot rearrange is left to the numeric solver.
Expr? isolate(Equation equation, String unknown) =>
    isolateWithInfo(equation, unknown)?.expression;

/// [isolate], also reporting whether a root was discarded.
Isolation? isolateWithInfo(Equation equation, String unknown) {
  final inLeft = equation.lhs.occurrences(unknown);
  final inRight = equation.rhs.occurrences(unknown);
  if (inLeft + inRight != 1) return null;

  var side = inLeft == 1 ? equation.lhs : equation.rhs;
  var other = inLeft == 1 ? equation.rhs : equation.lhs;
  var ambiguous = false;

  while (true) {
    switch (side) {
      case VarRef(:final name) when name == unknown:
        return Isolation(other, ambiguous: ambiguous);
      case Unary(:final operand):
        side = operand;
        other = Unary('-', other);
      case Binary(:final op, :final left, :final right):
        final inL = left.occurrences(unknown) == 1;
        switch (op) {
          case '+':
            other = Binary('-', other, inL ? right : left);
            side = inL ? left : right;
          case '-':
            if (inL) {
              other = Binary('+', other, right);
              side = left;
            } else {
              other = Binary('-', left, other);
              side = right;
            }
          case '*':
            other = Binary('/', other, inL ? right : left);
            side = inL ? left : right;
          case '/':
            if (inL) {
              other = Binary('*', other, right);
              side = left;
            } else {
              other = Binary('/', left, other);
              side = right;
            }
          case '^':
            if (inL) {
              final exponent = _literalValue(right);
              if (exponent != null &&
                  exponent == exponent.roundToDouble() &&
                  exponent.round().isEven) {
                ambiguous = true;
              }
              other =
                  Binary('^', other, Binary('/', const NumberLit(1), right));
              side = left;
            } else {
              other = Binary('/', Call('ln', [other]), Call('ln', [left]));
              side = right;
            }
          default:
            return null;
        }
      case Call(:final name, :final args)
          when args.length == 1 && args.single.occurrences(unknown) == 1:
        switch (name) {
          case 'sqrt':
            other = Binary('^', other, const NumberLit(2));
          case 'exp':
            other = Call('ln', [other]);
          case 'ln':
            other = Call('exp', [other]);
          case 'log10':
            other = Binary('^', const NumberLit(10), other);
          default:
            return null;
        }
        side = args.single;
      case Call(:final name, :final args)
          when args.length == 2 &&
              args[1] is StringLit &&
              args[0].occurrences(unknown) == 1 &&
              (name == 'inUnit' || name == 'fromUnit'):
        other =
            Call(name == 'inUnit' ? 'fromUnit' : 'inUnit', [other, args[1]]);
        side = args[0];
      default:
        return null;
    }
  }
}

/// Folds a subtree of numeric literals; null when it depends on anything
/// else.
double? _literalValue(Expr expr) => switch (expr) {
      NumberLit(:final value) => value,
      Unary(:final operand) => switch (_literalValue(operand)) {
          final double v => -v,
          null => null,
        },
      Binary(:final op, :final left, :final right) => switch ((
          _literalValue(left),
          _literalValue(right)
        )) {
          (final double a, final double b) => switch (op) {
              '+' => a + b,
              '-' => a - b,
              '*' => a * b,
              '/' => b == 0 ? null : a / b,
              _ => null,
            },
          _ => null,
        },
      _ => null,
    };
