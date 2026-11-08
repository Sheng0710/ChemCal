import 'package:meta/meta.dart';

/// A node in a parsed mathematical expression.
@immutable
sealed class Expr {
  const Expr();

  /// Number of nodes in this subtree.
  int get size;

  /// How many times the identifier [name] appears in this subtree.
  int occurrences(String name);

  /// Every identifier referenced in this subtree, excluding function names.
  Set<String> get identifiers;

  /// Fully parenthesised source text. Used for display and by tests to
  /// check the tree shape without depending on class internals.
  String toSource();

  @override
  String toString() => toSource();
}

final class NumberLit extends Expr {
  const NumberLit(this.value);
  final double value;

  @override
  int get size => 1;
  @override
  int occurrences(String name) => 0;
  @override
  Set<String> get identifiers => const {};
  @override
  String toSource() {
    if (value == value.truncateToDouble() && value.abs() < 1e15) {
      return value.toInt().toString();
    }
    return value.toString();
  }
}

final class StringLit extends Expr {
  const StringLit(this.value);
  final String value;

  @override
  int get size => 1;
  @override
  int occurrences(String name) => 0;
  @override
  Set<String> get identifiers => const {};
  @override
  String toSource() => '"$value"';
}

final class VarRef extends Expr {
  const VarRef(this.name);
  final String name;

  @override
  int get size => 1;
  @override
  int occurrences(String name) => name == this.name ? 1 : 0;
  @override
  Set<String> get identifiers => {name};
  @override
  String toSource() => name;
}

final class Unary extends Expr {
  const Unary(this.op, this.operand);
  final String op;
  final Expr operand;

  @override
  int get size => 1 + operand.size;
  @override
  int occurrences(String name) => operand.occurrences(name);
  @override
  Set<String> get identifiers => operand.identifiers;
  @override
  String toSource() => '($op${operand.toSource()})';
}

final class Binary extends Expr {
  const Binary(this.op, this.left, this.right);
  final String op;
  final Expr left;
  final Expr right;

  @override
  int get size => 1 + left.size + right.size;
  @override
  int occurrences(String name) =>
      left.occurrences(name) + right.occurrences(name);
  @override
  Set<String> get identifiers => {...left.identifiers, ...right.identifiers};
  @override
  String toSource() => '(${left.toSource()} $op ${right.toSource()})';
}

final class Call extends Expr {
  const Call(this.name, this.args);
  final String name;
  final List<Expr> args;

  @override
  int get size => 1 + args.fold<int>(0, (sum, a) => sum + a.size);
  @override
  int occurrences(String name) =>
      args.fold<int>(0, (sum, a) => sum + a.occurrences(name));
  @override
  Set<String> get identifiers => {for (final a in args) ...a.identifiers};
  @override
  String toSource() => '$name(${args.map((a) => a.toSource()).join(', ')})';
}

/// `lhs = rhs`, the stored form of every formula.
@immutable
final class Equation {
  const Equation(this.lhs, this.rhs);
  final Expr lhs;
  final Expr rhs;

  Set<String> get identifiers => {...lhs.identifiers, ...rhs.identifiers};

  int occurrences(String name) =>
      lhs.occurrences(name) + rhs.occurrences(name);

  String toSource() => '${lhs.toSource()} = ${rhs.toSource()}';

  @override
  String toString() => toSource();
}
