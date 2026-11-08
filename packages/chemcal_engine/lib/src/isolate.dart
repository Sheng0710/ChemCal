import 'expr/ast.dart';

/// Rearranges `lhs = rhs` to give [unknown] explicitly, or returns null.
///
/// Works when [unknown] appears exactly once and every operation between
/// it and the equals sign has an inverse. Powers return the principal
/// (non-negative) root, which is the physically meaningful one for the
/// quantities engineers solve for. Anything else is left to the numeric
/// solver, which handles implicit equations such as Colebrook–White.
Expr? isolate(Equation equation, String unknown) {
  final inLeft = equation.lhs.occurrences(unknown);
  final inRight = equation.rhs.occurrences(unknown);
  if (inLeft + inRight != 1) return null;

  var side = inLeft == 1 ? equation.lhs : equation.rhs;
  var other = inLeft == 1 ? equation.rhs : equation.lhs;

  while (true) {
    switch (side) {
      case VarRef(:final name) when name == unknown:
        return other;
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
      case Call(:final name, :final args) when args.length == 1:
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
      default:
        return null;
    }
  }
}
