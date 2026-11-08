# ChemCal Engine Implementation Plan — Part 4 (Expressions, Formulas, Solver)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans. Continues Parts 1–3; read Part 1's Global Constraints and Review Focus first.

**Spec:** `docs/superpowers/specs/2026-11-09-chemcal-design.md`

Covers Tasks 11–16. On completion the engine is feature-complete for v1.

**Gradient id convention:** this matters across all of these tasks.
- `0` belongs to the solver's unknown. It is registered with `u = 1`, so its term is exactly `df/dx`.
- Positive ids `1..n` belong to user input variables, numbered in declaration order.
- Negative ids belong to element atomic weights, set by `elementGradientId` in Task 10.

---

## Task 11: Expression lexer, AST and Pratt parser

**Files:**
- Create: `packages/chemcal_engine/lib/src/expr/ast.dart`
- Create: `packages/chemcal_engine/lib/src/expr/lexer.dart`
- Create: `packages/chemcal_engine/lib/src/expr/parser.dart`
- Modify: `packages/chemcal_engine/lib/chemcal_engine.dart`
- Test: `packages/chemcal_engine/test/expr_parser_test.dart`

**Interfaces:**
- Consumes: `FormulaSyntaxError`, `LimitExceededError` (Task 1)
- Produces:
  - `sealed class Expr` with `int get size`, `int occurrences(String name)`, `Set<String> get identifiers`, `String toSource()`
  - Subclasses: `NumberLit(double value)`, `StringLit(String value)`, `VarRef(String name)`, `Unary(String op, Expr operand)`, `Binary(String op, Expr left, Expr right)`, `Call(String name, List<Expr> args)`
  - `class Equation(Expr lhs, Expr rhs)` with `identifiers`, `occurrences(name)`, `toSource()`
  - `Expr parseExpression(String source)`, `Equation parseEquation(String source)`
  - `const int maxExpressionNodes = 2000`, `const int maxExpressionDepth = 64`

**This task owns Review Focus item 5** (hostile or runaway expression).

Operator binding powers. Exponentiation is right-associative and binds tighter than unary minus, so `-x^2` is `-(x^2)` as in written mathematics:

| Operator | Left bp | Right bp |
|---|---|---|
| `+ -` | 10 | 11 |
| `* /` | 20 | 21 |
| unary `-` | — | 30 |
| `^` | 41 | 40 |

- [ ] **Step 1: Write the failing test**

`packages/chemcal_engine/test/expr_parser_test.dart`:
```dart
import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

void main() {
  String round(String s) => parseExpression(s).toSource();

  group('literals and names', () {
    test('numbers, including engineering notation', () {
      expect((parseExpression('3.2e-5') as NumberLit).value, 3.2e-5);
      expect((parseExpression('.5') as NumberLit).value, 0.5);
      expect((parseExpression('1E3') as NumberLit).value, 1000);
    });

    test('identifiers allow underscores, digits and Greek letters', () {
      expect((parseExpression('N_A') as VarRef).name, 'N_A');
      expect((parseExpression('T2') as VarRef).name, 'T2');
      expect((parseExpression('ρ') as VarRef).name, 'ρ');
    });

    test('string literals in either quote style', () {
      expect((parseExpression('"H2SO4"') as StringLit).value, 'H2SO4');
      expect((parseExpression("'NaCl'") as StringLit).value, 'NaCl');
    });
  });

  group('precedence and associativity', () {
    test('multiplication binds tighter than addition', () {
      expect(round('a + b * c'), '(a + (b * c))');
    });

    test('subtraction and division are left-associative', () {
      expect(round('a - b - c'), '((a - b) - c)');
      expect(round('a / b / c'), '((a / b) / c)');
    });

    test('exponentiation is right-associative', () {
      expect(round('a ^ b ^ c'), '(a ^ (b ^ c))');
    });

    test('unary minus binds looser than exponentiation', () {
      expect(round('-x ^ 2'), '(-(x ^ 2))');
    });

    test('a negative exponent parses', () {
      expect(round('x ^ -1'), '(x ^ (-1))');
    });

    test('parentheses override precedence', () {
      expect(round('(a + b) * c'), '((a + b) * c)');
    });

    test('unary plus is accepted and dropped', () {
      expect(round('+a'), 'a');
    });
  });

  group('calls', () {
    test('a function call with arguments', () {
      final call = parseExpression('max(a, b)') as Call;
      expect(call.name, 'max');
      expect(call.args, hasLength(2));
    });

    test('a chemistry call with a string argument', () {
      final call = parseExpression('MW("H2SO4")') as Call;
      expect(call.name, 'MW');
      expect((call.args.single as StringLit).value, 'H2SO4');
    });

    test('a call with no arguments', () {
      expect((parseExpression('f()') as Call).args, isEmpty);
    });
  });

  group('characters pasted from documents', () {
    test('× and · multiply; the Unicode minus subtracts', () {
      expect(round('a × b'), '(a * b)');
      expect(round('a · b'), '(a * b)');
      expect(round('a − b'), '(a - b)');
    });
  });

  group('equations', () {
    test('split on a single equals sign', () {
      final eq = parseEquation('Re = rho * v * D / mu');
      expect(eq.lhs.toSource(), 'Re');
      expect(eq.identifiers, {'Re', 'rho', 'v', 'D', 'mu'});
    });

    test('count occurrences of a name on both sides', () {
      final eq = parseEquation('1/sqrt(f) = -2*log10(e/3.7 + 2.51/(Re*sqrt(f)))');
      expect(eq.occurrences('f'), 2);
      expect(eq.occurrences('Re'), 1);
    });

    test('an equation needs exactly one equals sign', () {
      expect(() => parseEquation('a + b'), throwsA(isA<FormulaSyntaxError>()));
      expect(() => parseEquation('a = b = c'), throwsA(isA<FormulaSyntaxError>()));
    });

    test('a bare expression may not contain an equals sign', () {
      expect(() => parseExpression('a = b'), throwsA(isA<FormulaSyntaxError>()));
    });
  });

  group('malformed input names the problem and its position', () {
    test('a missing closing parenthesis', () {
      expect(
        () => parseExpression('(a + b'),
        throwsA(isA<FormulaSyntaxError>()
            .having((e) => e.message, 'message', contains(')'))),
      );
    });

    test('a dangling operator', () {
      expect(() => parseExpression('a +'), throwsA(isA<FormulaSyntaxError>()));
    });

    test('two operands with no operator between them', () {
      // Implicit multiplication is refused: `2x` is ambiguous with
      // identifiers such as `x2`, and guessing is how wrong numbers happen.
      expect(
        () => parseExpression('2 x'),
        throwsA(isA<FormulaSyntaxError>()
            .having((e) => e.message, 'message', contains('operator'))),
      );
    });

    test('an unknown character', () {
      expect(
        () => parseExpression('a # b'),
        throwsA(isA<FormulaSyntaxError>()
            .having((e) => e.message, 'message', contains('#'))),
      );
    });

    test('an unterminated string', () {
      expect(() => parseExpression('MW("H2O)'), throwsA(isA<FormulaSyntaxError>()));
    });

    test('an empty expression', () {
      expect(() => parseExpression('   '), throwsA(isA<FormulaSyntaxError>()));
    });
  });

  group('limits', () {
    test('runaway nesting is refused before the stack overflows', () {
      final deep = '${'(' * 500}x${')' * 500}';
      expect(() => parseExpression(deep), throwsA(isA<LimitExceededError>()));
    });

    test('an enormous expression is refused', () {
      final huge = List.filled(3000, 'x').join(' + ');
      expect(() => parseExpression(huge), throwsA(isA<LimitExceededError>()));
    });

    test('a long but reasonable expression is accepted', () {
      final ok = List.filled(500, 'x').join(' + ');
      expect(parseExpression(ok).size, 999);
    });
  });
}
```

- [ ] **Step 2: Run it to make sure it fails**

Run: `cd packages/chemcal_engine && dart test test/expr_parser_test.dart`
Expected: FAIL — `Undefined name 'parseExpression'`.

- [ ] **Step 3: Implement the AST**

`packages/chemcal_engine/lib/src/expr/ast.dart`:
```dart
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
```

- [ ] **Step 4: Implement the lexer**

`packages/chemcal_engine/lib/src/expr/lexer.dart`:
```dart
import '../errors.dart';

enum TokenKind {
  number,
  identifier,
  string,
  plus,
  minus,
  star,
  slash,
  caret,
  lparen,
  rparen,
  comma,
  equals,
  end,
}

class Token {
  const Token(this.kind, this.text, this.position, [this.number]);
  final TokenKind kind;
  final String text;
  final int position;
  final double? number;

  @override
  String toString() => '$kind("$text")@$position';
}

/// Splits [source] into tokens.
///
/// Accepts the multiplication and minus characters people paste from
/// documents (`×`, `·`, `−`) so a formula copied out of a PDF works.
List<Token> tokenize(String source) {
  final tokens = <Token>[];
  var i = 0;
  while (i < source.length) {
    final c = source[i];
    if (c == ' ' || c == '\t' || c == '\n' || c == '\r') {
      i++;
      continue;
    }
    final start = i;
    switch (c) {
      case '+':
        tokens.add(Token(TokenKind.plus, c, start));
        i++;
        continue;
      case '-' || '−':
        tokens.add(Token(TokenKind.minus, '-', start));
        i++;
        continue;
      case '*' || '×' || '·':
        tokens.add(Token(TokenKind.star, '*', start));
        i++;
        continue;
      case '/':
        tokens.add(Token(TokenKind.slash, c, start));
        i++;
        continue;
      case '^':
        tokens.add(Token(TokenKind.caret, c, start));
        i++;
        continue;
      case '(':
        tokens.add(Token(TokenKind.lparen, c, start));
        i++;
        continue;
      case ')':
        tokens.add(Token(TokenKind.rparen, c, start));
        i++;
        continue;
      case ',':
        tokens.add(Token(TokenKind.comma, c, start));
        i++;
        continue;
      case '=':
        tokens.add(Token(TokenKind.equals, c, start));
        i++;
        continue;
      case '"' || "'":
        final close = source.indexOf(c, i + 1);
        if (close < 0) {
          throw FormulaSyntaxError(
            'the text starting at position $start is missing its closing $c',
          );
        }
        tokens.add(
          Token(TokenKind.string, source.substring(i + 1, close), start),
        );
        i = close + 1;
        continue;
    }
    if (_isDigit(c) || (c == '.' && i + 1 < source.length && _isDigit(source[i + 1]))) {
      while (i < source.length && _isDigit(source[i])) {
        i++;
      }
      if (i < source.length && source[i] == '.') {
        i++;
        while (i < source.length && _isDigit(source[i])) {
          i++;
        }
      }
      if (i < source.length && (source[i] == 'e' || source[i] == 'E')) {
        var j = i + 1;
        if (j < source.length && (source[j] == '+' || source[j] == '-')) j++;
        if (j < source.length && _isDigit(source[j])) {
          i = j;
          while (i < source.length && _isDigit(source[i])) {
            i++;
          }
        }
      }
      final text = source.substring(start, i);
      tokens.add(Token(TokenKind.number, text, start, double.parse(text)));
      continue;
    }
    if (_isIdentifierStart(c)) {
      while (i < source.length && _isIdentifierPart(source[i])) {
        i++;
      }
      tokens.add(
        Token(TokenKind.identifier, source.substring(start, i), start),
      );
      continue;
    }
    throw FormulaSyntaxError('unexpected character "$c" at position $start');
  }
  tokens.add(Token(TokenKind.end, '', source.length));
  return tokens;
}

bool _isDigit(String c) {
  final code = c.codeUnitAt(0);
  return code >= 0x30 && code <= 0x39;
}

bool _isIdentifierStart(String c) {
  final code = c.codeUnitAt(0);
  return (code >= 0x41 && code <= 0x5A) ||
      (code >= 0x61 && code <= 0x7A) ||
      code == 0x5F ||
      (code >= 0x0391 && code <= 0x03C9); // Greek
}

bool _isIdentifierPart(String c) => _isIdentifierStart(c) || _isDigit(c);
```

- [ ] **Step 5: Implement the parser**

`packages/chemcal_engine/lib/src/expr/parser.dart`:
```dart
import '../errors.dart';
import 'ast.dart';
import 'lexer.dart';

/// Structural caps so an imported formula cannot exhaust memory or stack.
const int maxExpressionNodes = 2000;
const int maxExpressionDepth = 64;

Expr parseExpression(String source) {
  final parser = _Parser(source);
  final expr = parser.parseTop();
  parser.expect(TokenKind.end, 'the end of the expression');
  _checkSize(expr);
  return expr;
}

Equation parseEquation(String source) {
  final parser = _Parser(source);
  final lhs = parser.parseTop();
  parser.expect(TokenKind.equals, '"=" between the two sides');
  final rhs = parser.parseTop();
  parser.expect(TokenKind.end, 'the end of the equation');
  final equation = Equation(lhs, rhs);
  _checkSize(lhs, rhs);
  return equation;
}

void _checkSize(Expr a, [Expr? b]) {
  final total = a.size + (b?.size ?? 0);
  if (total > maxExpressionNodes) {
    throw LimitExceededError(
      'the expression has $total parts, more than the limit of '
      '$maxExpressionNodes',
    );
  }
}

class _Parser {
  _Parser(String source) : _tokens = tokenize(source) {
    if (_tokens.length == 1) {
      throw const FormulaSyntaxError('the expression is empty');
    }
  }

  final List<Token> _tokens;
  int _index = 0;
  int _depth = 0;

  Token get _peek => _tokens[_index];
  Token _advance() => _tokens[_index++];

  Expr parseTop() => _parse(0);

  void expect(TokenKind kind, String what) {
    final token = _peek;
    if (token.kind != kind) {
      throw FormulaSyntaxError(
        'expected $what at position ${token.position}, found '
        '${_describe(token)}',
      );
    }
    _advance();
  }

  Expr _parse(int minBp) {
    _depth++;
    if (_depth > maxExpressionDepth) {
      throw const LimitExceededError(
        'the expression nests more than $maxExpressionDepth levels deep',
      );
    }
    var left = _parsePrefix();
    while (true) {
      final token = _peek;
      final bp = _infixBindingPower(token.kind);
      if (bp == null) {
        if (_startsOperand(token.kind)) {
          throw FormulaSyntaxError(
            'missing operator before ${_describe(token)} at position '
            '${token.position}',
          );
        }
        break;
      }
      final (leftBp, rightBp) = bp;
      if (leftBp < minBp) break;
      _advance();
      final right = _parse(rightBp);
      left = Binary(token.text, left, right);
    }
    _depth--;
    return left;
  }

  Expr _parsePrefix() {
    final token = _advance();
    switch (token.kind) {
      case TokenKind.number:
        return NumberLit(token.number!);
      case TokenKind.string:
        return StringLit(token.text);
      case TokenKind.identifier:
        if (_peek.kind == TokenKind.lparen) {
          _advance();
          final args = <Expr>[];
          if (_peek.kind != TokenKind.rparen) {
            args.add(_parse(0));
            while (_peek.kind == TokenKind.comma) {
              _advance();
              args.add(_parse(0));
            }
          }
          expect(TokenKind.rparen, '")" to close ${token.text}(');
          return Call(token.text, args);
        }
        return VarRef(token.text);
      case TokenKind.lparen:
        final inner = _parse(0);
        expect(TokenKind.rparen, '")" to match the "(" at position ${token.position}');
        return inner;
      case TokenKind.minus:
        return Unary('-', _parse(30));
      case TokenKind.plus:
        return _parse(30);
      default:
        throw FormulaSyntaxError(
          'expected a number, name or "(" at position ${token.position}, '
          'found ${_describe(token)}',
        );
    }
  }

  static (int, int)? _infixBindingPower(TokenKind kind) => switch (kind) {
        TokenKind.plus || TokenKind.minus => (10, 11),
        TokenKind.star || TokenKind.slash => (20, 21),
        TokenKind.caret => (41, 40),
        _ => null,
      };

  static bool _startsOperand(TokenKind kind) =>
      kind == TokenKind.number ||
      kind == TokenKind.identifier ||
      kind == TokenKind.string ||
      kind == TokenKind.lparen;

  static String _describe(Token token) =>
      token.kind == TokenKind.end ? 'the end of the text' : '"${token.text}"';
}
```

- [ ] **Step 6: Export them**

In `packages/chemcal_engine/lib/chemcal_engine.dart` add:
```dart
export 'src/expr/ast.dart';
export 'src/expr/lexer.dart' show tokenize, Token, TokenKind;
export 'src/expr/parser.dart';
```

- [ ] **Step 7: Run the tests, then the whole suite and the analyzer**

Run: `cd packages/chemcal_engine && dart test test/expr_parser_test.dart && dart test && dart analyze`
Expected: all PASS, `No issues found!`

- [ ] **Step 8: Commit**

```bash
git add -A
git commit -m "feat(engine): add expression lexer, AST and Pratt parser with limits"
```

---

## Task 12: Evaluator and dimension inference

**Files:**
- Create: `packages/chemcal_engine/lib/src/constants.dart`
- Create: `packages/chemcal_engine/lib/src/expr/evaluator.dart`
- Modify: `packages/chemcal_engine/lib/chemcal_engine.dart`
- Test: `packages/chemcal_engine/test/evaluator_test.dart`

**Interfaces:**
- Consumes: AST (Task 11), `Quantity` and maths functions (Tasks 4–5), `ChemicalFormula`, `molarMass`, `massFractions`, `molarMassDimension` (Tasks 9–10)
- Produces:
  - `class PhysicalConstant(String symbol, String name, Quantity value, String unitText)` and `final Map<String, PhysicalConstant> physicalConstants`
  - `Quantity evaluate(Expr expr, Map<String, Quantity> variables)`
  - `Dimension inferDimension(Expr expr, Map<String, Dimension> variables)`
  - `const Set<String> knownFunctions`
- Name resolution: a variable **shadows** a constant of the same name. A formula that declares its own `R` (say, a resistance) gets its own `R`.

**This task owns Review Focus item 4** (domain errors), through the evaluator surface.

- [ ] **Step 1: Write the failing test**

`packages/chemcal_engine/test/evaluator_test.dart`:
```dart
import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

Quantity eval(String s, [Map<String, Quantity> vars = const {}]) =>
    evaluate(parseExpression(s), vars);

void main() {
  group('arithmetic', () {
    test('respects precedence', () {
      expect(eval('2 + 3 * 4').value, 14);
      expect(eval('-2 ^ 2').value, -4);
      expect(eval('2 ^ 3 ^ 2').value, 512);
    });

    test('uses variables in SI units', () {
      final v = {
        'rho': Quantity.exact(998, Dimension.mass / Dimension.length.pow(3)),
        'v': Quantity.exact(2, Dimension.length / Dimension.time),
        'D': Quantity.exact(0.05, Dimension.length),
        'mu': Quantity.exact(1e-3, Dimension.mass / Dimension.length / Dimension.time),
      };
      final re = eval('rho * v * D / mu', v);
      expect(re.value, closeTo(99800, 1e-6));
      expect(re.dimension.isDimensionless, isTrue);
    });
  });

  group('constants', () {
    test('the gas constant is SI-exact', () {
      final r = eval('R');
      expect(r.value, 8.314462618);
      expect(r.standardUncertainty, 0.0);
      expect(
        r.dimension,
        const Dimension(mass: 2, length: 4, time: -4, amount: -2, temperature: -2),
      );
    });

    test('the other constants are present', () {
      expect(eval('N_A').value, 6.02214076e23);
      expect(eval('k_B').value, 1.380649e-23);
      expect(eval('g0').value, 9.80665);
      expect(eval('pi').value, closeTo(3.141592653589793, 1e-15));
      expect(eval('F').value, closeTo(96485.33212, 1e-4));
    });

    test('a variable shadows a constant of the same name', () {
      final r = eval('R', {'R': Quantity.exact(47, Dimension.dimensionless)});
      expect(r.value, 47);
    });
  });

  group('functions', () {
    test('maths functions dispatch', () {
      expect(eval('sqrt(16)').value, 4);
      expect(eval('ln(exp(2))').value, closeTo(2, 1e-12));
      expect(eval('log10(1000)').value, closeTo(3, 1e-12));
      expect(eval('max(2, 7)').value, 7);
      expect(eval('abs(-3)').value, 3);
    });

    test('log is refused because it is ambiguous', () {
      expect(
        () => eval('log(10)'),
        throwsA(isA<EvaluationError>()
            .having((e) => e.message, 'message', contains('ln'))
            .having((e) => e.message, 'message', contains('log10'))),
      );
    });

    test('the wrong number of arguments is named', () {
      expect(
        () => eval('sqrt(1, 2)'),
        throwsA(isA<EvaluationError>()
            .having((e) => e.message, 'message', contains('sqrt'))),
      );
    });

    test('an unknown function is named', () {
      expect(
        () => eval('frobnicate(1)'),
        throwsA(isA<EvaluationError>()
            .having((e) => e.message, 'message', contains('frobnicate'))),
      );
    });
  });

  group('chemistry functions', () {
    test('MW returns molar mass in kg/mol with uncertainty', () {
      final mw = eval('MW("H2SO4")');
      expect(mw.value, closeTo(0.098072, 1e-6));
      expect(mw.dimension, molarMassDimension);
      expect(mw.standardUncertainty, greaterThan(0));
    });

    test('MW links into an equation with units', () {
      final n = Quantity.exact(0.5, Dimension.amount);
      final m = eval('n * MW("H2SO4")', {'n': n});
      expect(m.dimension, Dimension.mass);
      expect(m.value * 1000, closeTo(49.036, 1e-3));
    });

    test('massFrac and atomCount', () {
      expect(eval('massFrac("H2O", "H")').value, closeTo(0.1119, 1e-4));
      expect(eval('atomCount("C6H12O6", "H")').value, 12);
    });

    test('a chemistry function needs a quoted formula', () {
      expect(
        () => eval('MW(x)', {'x': Quantity.exact(1)}),
        throwsA(isA<EvaluationError>()
            .having((e) => e.message, 'message', contains('quoted'))),
      );
    });

    test('a bad formula inside MW surfaces the parser error', () {
      expect(() => eval('MW("Xx2")'), throwsA(isA<UnknownElementError>()));
    });
  });

  group('errors a user would otherwise trust as numbers', () {
    test('an unknown name is reported', () {
      expect(
        () => eval('a + 1'),
        throwsA(isA<EvaluationError>()
            .having((e) => e.message, 'message', contains('"a"'))),
      );
    });

    test('domain errors are reported, never returned as NaN', () {
      expect(() => eval('ln(0)'), throwsA(isA<EvaluationError>()));
      expect(() => eval('ln(-1)'), throwsA(isA<EvaluationError>()));
      expect(() => eval('sqrt(-1)'), throwsA(isA<EvaluationError>()));
      expect(() => eval('0 ^ -1'), throwsA(isA<EvaluationError>()));
      expect(() => eval('1 / 0'), throwsA(isA<EvaluationError>()));
      expect(() => eval('1e308 * 1e308'), throwsA(isA<EvaluationError>()));
    });

    test('a bare string is not a value', () {
      expect(() => eval('"H2O" + 1'), throwsA(isA<EvaluationError>()));
    });

    test('dimension errors surface from evaluation', () {
      expect(
        () => eval('m + L', {
          'm': Quantity.exact(1, Dimension.mass),
          'L': Quantity.exact(1, Dimension.length),
        }),
        throwsA(isA<DimensionError>()),
      );
    });
  });

  group('dimension inference without values', () {
    const mass = Dimension.mass;
    const length = Dimension.length;

    test('infers products and quotients', () {
      expect(
        inferDimension(parseExpression('m / L ^ 3'), {'m': mass, 'L': length}),
        mass / length.pow(3),
      );
    });

    test('rejects adding mismatched dimensions', () {
      expect(
        () => inferDimension(parseExpression('m + L'), {'m': mass, 'L': length}),
        throwsA(isA<DimensionError>()),
      );
    });

    test('a constant exponent on a dimensional base is resolved', () {
      expect(
        inferDimension(parseExpression('L ^ (1/2)'), {'L': length}),
        length.pow(0.5),
      );
    });

    test('a variable exponent requires a dimensionless base', () {
      expect(
        () => inferDimension(
          parseExpression('L ^ n'),
          {'L': length, 'n': Dimension.dimensionless},
        ),
        throwsA(isA<DimensionError>()),
      );
    });

    test('sqrt halves, ln requires dimensionless, MW is kg/mol', () {
      expect(inferDimension(parseExpression('sqrt(A)'), {'A': length.pow(2)}), length);
      expect(
        () => inferDimension(parseExpression('ln(m)'), {'m': mass}),
        throwsA(isA<DimensionError>()),
      );
      expect(inferDimension(parseExpression('MW("H2O")'), {}), molarMassDimension);
    });

    test('does not trip over values that would be zero', () {
      // Evaluating with sample values would divide by zero here;
      // inference never touches values.
      expect(
        inferDimension(parseExpression('m / (a - a)'), {'m': mass, 'a': length}),
        mass / length,
      );
    });
  });
}
```

- [ ] **Step 2: Run it to make sure it fails**

Run: `cd packages/chemcal_engine && dart test test/evaluator_test.dart`
Expected: FAIL — `Undefined name 'evaluate'`.

- [ ] **Step 3: Implement the constants**

`packages/chemcal_engine/lib/src/constants.dart`:
```dart
import 'dart:math' as math;

import 'dimension.dart';
import 'quantity.dart';

/// A named physical or mathematical constant.
class PhysicalConstant {
  const PhysicalConstant(this.symbol, this.name, this.value, this.unitText);
  final String symbol;
  final String name;
  final Quantity value;
  final String unitText;
}

/// CODATA 2022 values. Every constant listed here is exact by the 2019 SI
/// definitions, or derived only from exact constants, so each carries zero
/// uncertainty. The engine represents that honestly; it does not invent a
/// tolerance.
final Map<String, PhysicalConstant> physicalConstants = {
  for (final c in <PhysicalConstant>[
    PhysicalConstant(
      'R',
      'Molar gas constant',
      Quantity.exact(
        8.314462618,
        const Dimension(mass: 2, length: 4, time: -4, amount: -2, temperature: -2),
      ),
      'J/(mol·K)',
    ),
    PhysicalConstant(
      'N_A',
      'Avogadro constant',
      Quantity.exact(6.02214076e23, const Dimension(amount: -2)),
      'mol^-1',
    ),
    PhysicalConstant(
      'k_B',
      'Boltzmann constant',
      Quantity.exact(
        1.380649e-23,
        const Dimension(mass: 2, length: 4, time: -4, temperature: -2),
      ),
      'J/K',
    ),
    PhysicalConstant(
      'F',
      'Faraday constant',
      Quantity.exact(
        96485.33212331001,
        const Dimension(current: 2, time: 2, amount: -2),
      ),
      'C/mol',
    ),
    PhysicalConstant(
      'sigma_SB',
      'Stefan–Boltzmann constant',
      Quantity.exact(
        5.670374419e-8,
        const Dimension(mass: 2, time: -6, temperature: -8),
      ),
      'W/(m²·K⁴)',
    ),
    PhysicalConstant(
      'g0',
      'Standard acceleration of gravity',
      Quantity.exact(9.80665, const Dimension(length: 2, time: -4)),
      'm/s²',
    ),
    PhysicalConstant('pi', 'Pi', Quantity.exact(math.pi), '1'),
    PhysicalConstant('e', "Euler's number", Quantity.exact(math.e), '1'),
  ])
    c.symbol: c,
};
```

- [ ] **Step 4: Implement the evaluator**

`packages/chemcal_engine/lib/src/expr/evaluator.dart`:
```dart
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
```

- [ ] **Step 5: Export them**

In `packages/chemcal_engine/lib/chemcal_engine.dart` add:
```dart
export 'src/constants.dart';
export 'src/expr/evaluator.dart';
```

- [ ] **Step 6: Run the tests, then the whole suite and the analyzer**

Run: `cd packages/chemcal_engine && dart test test/evaluator_test.dart && dart test && dart analyze`
Expected: all PASS, `No issues found!`

- [ ] **Step 7: Commit**

```bash
git add -A
git commit -m "feat(engine): add evaluator, CODATA constants and dimension inference"
```

---

## Task 13: Formula model and symbolic isolation

**Files:**
- Create: `packages/chemcal_engine/lib/src/formula.dart`
- Create: `packages/chemcal_engine/lib/src/isolate.dart`
- Modify: `packages/chemcal_engine/lib/chemcal_engine.dart`
- Test: `packages/chemcal_engine/test/formula_test.dart`
- Test: `packages/chemcal_engine/test/isolate_test.dart`

**Interfaces:**
- Consumes: `parseEquation`, `Equation`, `Expr` (Task 11), `inferDimension` (Task 12), `UnitRegistry` (Task 7), `physicalConstants`
- Produces:
  - `class VariableSpec({required String symbol, String name = '', required String unit, double? defaultValue, double defaultUncertainty = 0})`
  - `class Formula` with `factory Formula.parse({required String name, required String source, required List<VariableSpec> variables, UnitRegistry? registry})`, fields `name`, `source`, `equation`, `variables`; `VariableSpec variable(String symbol)`; `List<String> get symbols`; `Unit unitOf(String symbol, UnitRegistry registry)`
  - `Expr? isolate(Equation equation, String unknown)` — returns an expression giving `unknown` explicitly, or `null` when the unknown occurs more than once or passes through a non-invertible function

`Formula.parse` validates, in this order, and reports the first failure:
1. The source parses as an equation.
2. Every identifier in the equation is a declared variable or a known constant.
3. Every declared variable appears in the equation (an unused declaration is almost always a typo).
4. Symbols are unique.
5. Every unit expression parses.
6. Both sides have the same dimension, by inference, with no values.

- [ ] **Step 1: Write the failing test for isolation**

`packages/chemcal_engine/test/isolate_test.dart`:
```dart
import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

/// Isolates [unknown], then evaluates the result with plain numbers.
double solved(String equation, String unknown, Map<String, double> values) {
  final expr = isolate(parseEquation(equation), unknown);
  expect(expr, isNotNull, reason: 'could not isolate $unknown');
  return evaluate(expr!, {
    for (final e in values.entries) e.key: Quantity.exact(e.value),
  }).value;
}

void main() {
  test('an unknown already alone on the left', () {
    expect(solved('y = a + b', 'y', {'a': 2, 'b': 3}), 5);
  });

  test('an unknown alone on the right', () {
    expect(solved('a + b = y', 'y', {'a': 2, 'b': 3}), 5);
  });

  test('through addition and subtraction on either side', () {
    expect(solved('y = a + x', 'x', {'y': 10, 'a': 3}), 7);
    expect(solved('y = x - a', 'x', {'y': 10, 'a': 3}), 13);
    expect(solved('y = a - x', 'x', {'y': 10, 'a': 3}), -7);
  });

  test('through multiplication and division on either side', () {
    expect(solved('y = a * x', 'x', {'y': 12, 'a': 3}), 4);
    expect(solved('y = x / a', 'x', {'y': 4, 'a': 3}), 12);
    expect(solved('y = a / x', 'x', {'y': 4, 'a': 12}), 3);
  });

  test('through a power, returning the principal root', () {
    expect(solved('y = x ^ 2', 'x', {'y': 9}), closeTo(3, 1e-12));
    expect(solved('y = a ^ x', 'x', {'y': 8, 'a': 2}), closeTo(3, 1e-12));
  });

  test('through invertible functions', () {
    expect(solved('y = sqrt(x)', 'x', {'y': 3}), closeTo(9, 1e-12));
    expect(solved('y = exp(x)', 'x', {'y': 1}), closeTo(0, 1e-12));
    expect(solved('y = ln(x)', 'x', {'y': 0}), closeTo(1, 1e-12));
    expect(solved('y = log10(x)', 'x', {'y': 2}), closeTo(100, 1e-12));
  });

  test('through unary minus', () {
    expect(solved('y = -x', 'x', {'y': 4}), -4);
  });

  test('the ideal gas law for every variable', () {
    const eq = 'P * V = n * R * T';
    const values = {'P': 101325.0, 'V': 0.0224, 'n': 1.0, 'T': 273.15};
    for (final unknown in ['P', 'V', 'n', 'T']) {
      final known = Map.of(values)..remove(unknown);
      expect(
        solved(eq, unknown, known),
        closeTo(values[unknown]!, values[unknown]! * 2e-3),
        reason: unknown,
      );
    }
  });

  test('returns null when the unknown appears twice', () {
    expect(isolate(parseEquation('1/sqrt(f) = 2 * log10(a + b/sqrt(f))'), 'f'), isNull);
  });

  test('returns null through a non-invertible function', () {
    expect(isolate(parseEquation('y = sin(x)'), 'x'), isNull);
    expect(isolate(parseEquation('y = max(x, a)'), 'x'), isNull);
  });

  test('returns null when the unknown is absent', () {
    expect(isolate(parseEquation('y = a + b'), 'x'), isNull);
  });
}
```

- [ ] **Step 2: Write the failing test for the formula model**

`packages/chemcal_engine/test/formula_test.dart`:
```dart
import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

void main() {
  Formula reynolds() => Formula.parse(
        name: 'Reynolds number',
        source: 'Re = rho * v * D / mu',
        variables: const [
          VariableSpec(symbol: 'Re', unit: '1'),
          VariableSpec(symbol: 'rho', name: 'Density', unit: 'kg/m3'),
          VariableSpec(symbol: 'v', name: 'Velocity', unit: 'm/s'),
          VariableSpec(symbol: 'D', name: 'Diameter', unit: 'm'),
          VariableSpec(symbol: 'mu', name: 'Viscosity', unit: 'Pa*s'),
        ],
      );

  test('a valid formula parses and exposes its parts', () {
    final f = reynolds();
    expect(f.name, 'Reynolds number');
    expect(f.symbols, ['Re', 'rho', 'v', 'D', 'mu']);
    expect(f.variable('rho').name, 'Density');
  });

  test('a constant need not be declared', () {
    expect(
      () => Formula.parse(
        name: 'Ideal gas',
        source: 'P * V = n * R * T',
        variables: const [
          VariableSpec(symbol: 'P', unit: 'Pa'),
          VariableSpec(symbol: 'V', unit: 'm3'),
          VariableSpec(symbol: 'n', unit: 'mol'),
          VariableSpec(symbol: 'T', unit: 'K'),
        ],
      ),
      returnsNormally,
    );
  });

  test('an undeclared variable is named', () {
    expect(
      () => Formula.parse(
        name: 'x',
        source: 'y = a + b',
        variables: const [
          VariableSpec(symbol: 'y', unit: '1'),
          VariableSpec(symbol: 'a', unit: '1'),
        ],
      ),
      throwsA(isA<FormulaSyntaxError>()
          .having((e) => e.message, 'message', contains('"b"'))),
    );
  });

  test('an unused declared variable is named, since it is usually a typo', () {
    expect(
      () => Formula.parse(
        name: 'x',
        source: 'y = a',
        variables: const [
          VariableSpec(symbol: 'y', unit: '1'),
          VariableSpec(symbol: 'a', unit: '1'),
          VariableSpec(symbol: 'aa', unit: '1'),
        ],
      ),
      throwsA(isA<FormulaSyntaxError>()
          .having((e) => e.message, 'message', contains('"aa"'))),
    );
  });

  test('a duplicate symbol is refused', () {
    expect(
      () => Formula.parse(
        name: 'x',
        source: 'y = a',
        variables: const [
          VariableSpec(symbol: 'y', unit: '1'),
          VariableSpec(symbol: 'a', unit: '1'),
          VariableSpec(symbol: 'a', unit: 'm'),
        ],
      ),
      throwsA(isA<FormulaSyntaxError>()),
    );
  });

  test('an unknown unit is named', () {
    expect(
      () => Formula.parse(
        name: 'x',
        source: 'y = a',
        variables: const [
          VariableSpec(symbol: 'y', unit: 'flurbs'),
          VariableSpec(symbol: 'a', unit: 'flurbs'),
        ],
      ),
      throwsA(isA<UnitError>()),
    );
  });

  test('mismatched sides are refused when the formula is written', () {
    expect(
      () => Formula.parse(
        name: 'Wrong Reynolds',
        source: 'Re = rho * v * D',
        variables: const [
          VariableSpec(symbol: 'Re', unit: '1'),
          VariableSpec(symbol: 'rho', unit: 'kg/m3'),
          VariableSpec(symbol: 'v', unit: 'm/s'),
          VariableSpec(symbol: 'D', unit: 'm'),
        ],
      ),
      throwsA(isA<DimensionError>()
          .having((e) => e.message, 'message', contains('left'))),
    );
  });

  test('an affine unit is accepted for a variable', () {
    // Variables may be entered in degC; conversion happens on entry.
    expect(
      () => Formula.parse(
        name: 'T',
        source: 'T2 = T1 + dT',
        variables: const [
          VariableSpec(symbol: 'T2', unit: '°C'),
          VariableSpec(symbol: 'T1', unit: '°C'),
          VariableSpec(symbol: 'dT', unit: 'Δ°C'),
        ],
      ),
      returnsNormally,
    );
  });
}
```

- [ ] **Step 3: Run both to make sure they fail**

Run: `cd packages/chemcal_engine && dart test test/isolate_test.dart test/formula_test.dart`
Expected: FAIL — `Undefined name 'isolate'`.

- [ ] **Step 4: Implement isolation**

`packages/chemcal_engine/lib/src/isolate.dart`:
```dart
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
              other = Binary('^', other, Binary('/', const NumberLit(1), right));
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
```

- [ ] **Step 5: Implement the formula model**

`packages/chemcal_engine/lib/src/formula.dart`:
```dart
import 'package:meta/meta.dart';

import 'constants.dart';
import 'dimension.dart';
import 'errors.dart';
import 'expr/ast.dart';
import 'expr/evaluator.dart';
import 'expr/parser.dart';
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
        throw FormulaSyntaxError('the variable "${v.symbol}" is declared twice');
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

    final dimensions = <String, Dimension>{
      for (final v in variables) v.symbol: units.parse(v.unit).dimension,
    };
    final left = inferDimension(equation.lhs, dimensions);
    final right = inferDimension(equation.rhs, dimensions);
    if (left != right) {
      throw DimensionError(
        'the left side has dimension ${left.symbolic} but the right side has '
        'dimension ${right.symbolic}',
      );
    }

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
```

- [ ] **Step 6: Export them**

In `packages/chemcal_engine/lib/chemcal_engine.dart` add:
```dart
export 'src/formula.dart';
export 'src/isolate.dart';
```

- [ ] **Step 7: Run the tests, then the whole suite and the analyzer**

Run: `cd packages/chemcal_engine && dart test test/isolate_test.dart test/formula_test.dart && dart test && dart analyze`
Expected: all PASS, `No issues found!`

- [ ] **Step 8: Commit**

```bash
git add -A
git commit -m "feat(engine): add Formula model with validation and symbolic isolation"
```

---

## Task 14: Brent solver and solveFormula

**Files:**
- Create: `packages/chemcal_engine/lib/src/brent.dart`
- Create: `packages/chemcal_engine/lib/src/solve.dart`
- Modify: `packages/chemcal_engine/lib/src/gradient.dart` (add `Gradient.fromTerms`)
- Modify: `packages/chemcal_engine/lib/chemcal_engine.dart`
- Test: `packages/chemcal_engine/test/brent_test.dart`
- Test: `packages/chemcal_engine/test/solve_test.dart`

**Interfaces:**
- Consumes: everything above
- Produces:
  - `factory Gradient.fromTerms(Map<int, double> terms)` (drops zero terms)
  - `double brent(double Function(double) f, double a, double b, {double tolerance = 1e-13, int maxIterations = 200})`
  - `(double, double) findBracket(double Function(double) f, double guess)`
  - `class InputValue(double value, {double uncertainty = 0, String? unit})`
  - `enum SolveMethod { isolated, numeric }`
  - `class SolveResult` with `String unknown`, `Quantity quantity` (SI), `Unit unit`, `SolveMethod method`, `double get value` (in `unit`), `double get uncertainty` (in `unit`)
  - `SolveResult solveFormula(Formula formula, String unknown, Map<String, InputValue> inputs, {UnitRegistry? registry, String? outputUnit, double? guess})`

**This task owns Review Focus item 2** (solver with no root).

Uncertainty through a numeric solve uses the implicit function theorem. At the root, evaluate `g = lhs − rhs` with the unknown registered under id `0` and `u = 1`. Then `g`'s term for id 0 is `∂g/∂x`, and the term for each input `j` is `(∂g/∂y_j)·u_j`. The result's term for input `j` is `−term_j / ∂g/∂x`.

- [ ] **Step 1: Write the failing test for the root finder**

`packages/chemcal_engine/test/brent_test.dart`:
```dart
import 'dart:math' as math;

import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

void main() {
  test('finds a simple root to full precision', () {
    expect(brent((x) => x * x - 2, 0, 2), closeTo(math.sqrt2, 1e-12));
  });

  test('accepts the bracket in either order', () {
    expect(brent((x) => x - 1, 5, -5), closeTo(1, 1e-12));
  });

  test('returns an endpoint that is itself a root', () {
    expect(brent((x) => x - 3, 3, 10), 3);
  });

  test('refuses a bracket with no sign change', () {
    expect(
      () => brent((x) => x * x + 1, -1, 1),
      throwsA(isA<SolverError>()
          .having((e) => e.message, 'message', contains('sign'))),
    );
  });

  test('refuses a function that is not finite in the bracket', () {
    expect(() => brent((x) => double.nan, 0, 1), throwsA(isA<SolverError>()));
  });

  test('findBracket locates a root far from the guess', () {
    final (a, b) = findBracket((x) => x - 1e6, 1);
    expect(a <= 1e6 && 1e6 <= b, isTrue);
  });

  test('findBracket locates a negative root', () {
    final (a, b) = findBracket((x) => x + 50, 1);
    expect(a <= -50 && -50 <= b, isTrue);
  });

  test('findBracket survives regions where the function throws', () {
    // ln is undefined for x <= 0; the root is at x = 1.
    double f(double x) {
      if (x <= 0) throw const EvaluationError('ln of non-positive value');
      return math.log(x);
    }

    final (a, b) = findBracket(f, 0.001);
    expect(brent(f, a, b), closeTo(1, 1e-12));
  });

  test('findBracket reports a function with no root at all', () {
    expect(
      () => findBracket((x) => x * x + 1, 1),
      throwsA(isA<SolverError>()
          .having((e) => e.message, 'message', contains('no solution'))),
    );
  });
}
```

- [ ] **Step 2: Write the failing test for solveFormula**

`packages/chemcal_engine/test/solve_test.dart`:
```dart
import 'dart:math' as math;

import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

final idealGas = Formula.parse(
  name: 'Ideal gas law',
  source: 'P * V = n * R * T',
  variables: const [
    VariableSpec(symbol: 'P', unit: 'Pa'),
    VariableSpec(symbol: 'V', unit: 'm3'),
    VariableSpec(symbol: 'n', unit: 'mol'),
    VariableSpec(symbol: 'T', unit: 'K'),
  ],
);

final colebrook = Formula.parse(
  name: 'Colebrook–White',
  source: '1/sqrt(f) = -2 * log10(eps/(3.7*D) + 2.51/(Re*sqrt(f)))',
  variables: const [
    VariableSpec(symbol: 'f', unit: '1', defaultValue: 0.02),
    VariableSpec(symbol: 'eps', unit: 'm'),
    VariableSpec(symbol: 'D', unit: 'm'),
    VariableSpec(symbol: 'Re', unit: '1'),
  ],
);

void main() {
  test('an explicit unknown is solved by isolation', () {
    final r = solveFormula(idealGas, 'T', const {
      'P': InputValue(101325),
      'V': InputValue(22.414, unit: 'L'),
      'n': InputValue(1),
    });
    expect(r.method, SolveMethod.isolated);
    expect(r.value, closeTo(273.150371, 1e-5));
  });

  test('the answer can be shown in an affine unit', () {
    final r = solveFormula(
      idealGas,
      'T',
      const {
        'P': InputValue(1, unit: 'atm'),
        'V': InputValue(22.414, unit: 'L'),
        'n': InputValue(1),
      },
      outputUnit: '°C',
    );
    expect(r.value, closeTo(0.0004, 1e-3));
    expect(r.unit.symbol, '°C');
  });

  test('inputs in degrees Celsius are converted before use', () {
    // Review Focus 1: 25 degC must be used as 298.15 K, not 25.
    final r = solveFormula(idealGas, 'P', const {
      'V': InputValue(1),
      'n': InputValue(1),
      'T': InputValue(25, unit: '°C'),
    });
    expect(r.value, closeTo(8.314462618 * 298.15, 1e-6));
  });

  test('an input unit of the wrong dimension is refused by name', () {
    expect(
      () => solveFormula(idealGas, 'T', const {
        'P': InputValue(1, unit: 'kg'),
        'V': InputValue(1),
        'n': InputValue(1),
      }),
      throwsA(isA<DimensionError>()
          .having((e) => e.message, 'message', contains('P'))),
    );
  });

  test('a missing input is named', () {
    expect(
      () => solveFormula(idealGas, 'T', const {
        'P': InputValue(1),
        'V': InputValue(1),
      }),
      throwsA(isA<EvaluationError>()
          .having((e) => e.message, 'message', contains('"n"'))),
    );
  });

  test('an unknown that is not a variable is named', () {
    expect(
      () => solveFormula(idealGas, 'Q', const {}),
      throwsA(isA<EvaluationError>()
          .having((e) => e.message, 'message', contains('"Q"'))),
    );
  });

  test('isolated uncertainty matches the analytic relative sum', () {
    // T = PV/(nR): relative uncertainties add in quadrature.
    final r = solveFormula(idealGas, 'T', const {
      'P': InputValue(101325, uncertainty: 1013.25), // 1%
      'V': InputValue(0.022414, uncertainty: 0.00044828), // 2%
      'n': InputValue(1),
    });
    expect(
      r.uncertainty / r.value,
      closeTo(math.sqrt(0.01 * 0.01 + 0.02 * 0.02), 1e-9),
    );
  });

  test('an implicit equation is solved numerically', () {
    final r = solveFormula(colebrook, 'f', const {
      'eps': InputValue(4.5e-5),
      'D': InputValue(0.1),
      'Re': InputValue(1e5),
    });
    expect(r.method, SolveMethod.numeric);
    expect(r.value, closeTo(0.0201203059, 1e-9));
  });

  test('numeric uncertainty agrees with a finite-difference estimate', () {
    const uRe = 2000.0;
    final r = solveFormula(colebrook, 'f', const {
      'eps': InputValue(4.5e-5),
      'D': InputValue(0.1),
      'Re': InputValue(1e5, uncertainty: uRe),
    });
    double fAt(double re) => solveFormula(colebrook, 'f', {
          'eps': const InputValue(4.5e-5),
          'D': const InputValue(0.1),
          'Re': InputValue(re),
        }).value;
    const h = 10.0;
    final slope = (fAt(1e5 + h) - fAt(1e5 - h)) / (2 * h);
    expect(r.uncertainty, closeTo((slope * uRe).abs(), 1e-8));
  });

  test('a solve with no solution says so instead of returning garbage', () {
    // Review Focus 2.
    final f = Formula.parse(
      name: 'No root',
      source: 'y = x^2 + 1',
      variables: const [
        VariableSpec(symbol: 'y', unit: '1'),
        VariableSpec(symbol: 'x', unit: '1'),
      ],
    );
    // x^2 + 1 = 0 has no real solution; isolation tries (y-1)^(1/2) of a
    // negative number and must fail loudly, never return NaN.
    expect(
      () => solveFormula(f, 'x', const {'y': InputValue(0)}),
      throwsA(isA<ChemCalError>()),
    );
  });

  test('molar mass inside a formula solves both ways', () {
    final f = Formula.parse(
      name: 'Mass from moles',
      source: 'm = n * MW("H2SO4")',
      variables: const [
        VariableSpec(symbol: 'm', unit: 'g'),
        VariableSpec(symbol: 'n', unit: 'mol'),
      ],
    );
    final m = solveFormula(f, 'm', const {'n': InputValue(0.5)});
    expect(m.value, closeTo(49.036, 1e-3));
    expect(m.uncertainty, greaterThan(0));
    final n = solveFormula(f, 'n', const {'m': InputValue(49.036)});
    expect(n.value, closeTo(0.5, 1e-6));
  });
}
```

- [ ] **Step 3: Run both to make sure they fail**

Run: `cd packages/chemcal_engine && dart test test/brent_test.dart test/solve_test.dart`
Expected: FAIL — `Undefined name 'brent'`.

- [ ] **Step 4: Add `Gradient.fromTerms`**

In `packages/chemcal_engine/lib/src/gradient.dart`, inside `class Gradient`, after `Gradient.linear`:
```dart
  /// Builds a gradient from explicit terms, dropping zeros. Used by the
  /// solver to assemble implicit-function-theorem terms.
  factory Gradient.fromTerms(Map<int, double> terms) {
    final out = Map<int, double>.of(terms)..removeWhere((_, v) => v == 0);
    if (out.isEmpty) return _exact;
    return Gradient._(out);
  }
```

- [ ] **Step 5: Implement the root finder**

`packages/chemcal_engine/lib/src/brent.dart`:
```dart
import 'dart:math' as math;

import 'errors.dart';

/// Brent's method: bisection's guarantee with inverse-quadratic speed.
///
/// [a] and [b] must bracket a sign change. Throws [SolverError] rather
/// than returning an untrustworthy value.
double brent(
  double Function(double) f,
  double a,
  double b, {
  double tolerance = 1e-13,
  int maxIterations = 200,
}) {
  var fa = f(a);
  var fb = f(b);
  if (!fa.isFinite || !fb.isFinite) {
    throw SolverError('the equation is not finite at the ends of [$a, $b]');
  }
  if (fa == 0) return a;
  if (fb == 0) return b;
  if (fa.sign == fb.sign) {
    throw SolverError('no sign change between $a and $b, so no root is bracketed');
  }
  if (fa.abs() < fb.abs()) {
    (a, b) = (b, a);
    (fa, fb) = (fb, fa);
  }
  var c = a;
  var fc = fa;
  var d = b - a;
  var bisected = true;

  for (var i = 0; i < maxIterations; i++) {
    if (fb == 0) return b;
    final tol = 2 * 2.220446049250313e-16 * b.abs() + tolerance;
    if ((b - a).abs() <= tol) return b;

    double s;
    if (fa != fc && fb != fc) {
      s = a * fb * fc / ((fa - fb) * (fa - fc)) +
          b * fa * fc / ((fb - fa) * (fb - fc)) +
          c * fa * fb / ((fc - fa) * (fc - fb));
    } else {
      s = b - fb * (b - a) / (fb - fa);
    }

    final lo = math.min((3 * a + b) / 4, b);
    final hi = math.max((3 * a + b) / 4, b);
    final useBisection = s < lo ||
        s > hi ||
        (bisected && (s - b).abs() >= (b - c).abs() / 2) ||
        (!bisected && (s - b).abs() >= (c - d).abs() / 2) ||
        (bisected && (b - c).abs() < tol) ||
        (!bisected && (c - d).abs() < tol);
    if (useBisection) {
      s = (a + b) / 2;
      bisected = true;
    } else {
      bisected = false;
    }

    final fs = f(s);
    if (!fs.isFinite) {
      throw SolverError('the equation is not finite at $s inside the bracket');
    }
    d = c;
    c = b;
    fc = fb;
    if (fa.sign != fs.sign) {
      b = s;
      fb = fs;
    } else {
      a = s;
      fa = fs;
    }
    if (fa.abs() < fb.abs()) {
      (a, b) = (b, a);
      (fa, fb) = (fb, fa);
    }
  }
  throw SolverError('no convergence after $maxIterations iterations');
}

/// Searches outward from [guess] on a geometric grid, positive values
/// first, for two adjacent points where [f] changes sign. Points where
/// [f] throws a [ChemCalError] or is not finite are skipped, so a domain
/// boundary such as ln(0) does not stop the search.
(double, double) findBracket(double Function(double) f, double guess) {
  final start = guess == 0 || !guess.isFinite ? 1.0 : guess.abs();

  double? safe(double x) {
    try {
      final y = f(x);
      return y.isFinite ? y : null;
    } on ChemCalError {
      return null;
    }
  }

  // Sample the sign of the guess side first, then the opposite sign.
  for (final sign in guess < 0 ? const [-1.0, 1.0] : const [1.0, -1.0]) {
    final points = <double>[
      for (var k = -60; k <= 60; k++) sign * start * math.pow(2.0, k / 2),
    ]..sort();
    final values = [for (final x in points) safe(x)];
    // Prefer the sign change nearest the guess.
    final order = List<int>.generate(points.length - 1, (i) => i)
      ..sort((i, j) => ((points[i] - sign * start).abs())
          .compareTo((points[j] - sign * start).abs()));
    for (final i in order) {
      final y0 = values[i];
      final y1 = values[i + 1];
      if (y0 == null || y1 == null) continue;
      if (y0 == 0) return (points[i], points[i]);
      if (y0.sign != y1.sign) return (points[i], points[i + 1]);
    }
  }
  // The root may sit exactly at zero.
  final atZero = safe(0);
  if (atZero == 0) return (0, 0);
  throw const SolverError(
    'no solution was found: the equation never changes sign over the '
    'searched range',
  );
}
```

`brent` must accept a degenerate bracket `(r, r)` where `f(r) == 0`; the `fa == 0` early return already handles it.

- [ ] **Step 6: Implement solveFormula**

`packages/chemcal_engine/lib/src/solve.dart`:
```dart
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
  final resultUnit = outputUnit == null ? declaredUnit : units.parse(outputUnit);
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
```

- [ ] **Step 7: Export them**

In `packages/chemcal_engine/lib/chemcal_engine.dart` add:
```dart
export 'src/brent.dart';
export 'src/solve.dart';
```

- [ ] **Step 8: Run the tests, then the whole suite and the analyzer**

Run: `cd packages/chemcal_engine && dart test test/brent_test.dart test/solve_test.dart && dart test && dart analyze`
Expected: all PASS, `No issues found!`

- [ ] **Step 9: Commit**

```bash
git add -A
git commit -m "feat(engine): add Brent solver and solveFormula with implicit uncertainty"
```

---

## Task 15: Monte Carlo verification of uncertainty

**Files:**
- Test: `packages/chemcal_engine/test/monte_carlo_test.dart`

**Interfaces:**
- Consumes: `solveFormula`, `Formula`, `InputValue`
- Produces: tests only. This is the evidence that the ± figures can be trusted.

Each case draws 200,000 samples of every input from a normal distribution with the stated mean and standard deviation, pushes each sample through the same formula with no uncertainty, and compares the sample standard deviation of the outputs with the analytic AD value. Inputs use relative uncertainties of 1% or less, the regime where first-order propagation is valid. Agreement within 3% is required. The sampling error of a standard deviation at this sample size is about 0.16%, so 3% leaves room for genuine second-order effects while still catching any propagation bug.

- [ ] **Step 1: Write the test**

`packages/chemcal_engine/test/monte_carlo_test.dart`:
```dart
import 'dart:math' as math;

import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

const int samples = 200000;

double _std(List<double> xs) {
  final mean = xs.reduce((a, b) => a + b) / xs.length;
  var sum = 0.0;
  for (final x in xs) {
    sum += (x - mean) * (x - mean);
  }
  return math.sqrt(sum / (xs.length - 1));
}

/// Checks the analytic uncertainty against a Monte Carlo estimate.
void verify(
  String label,
  Formula formula,
  String unknown,
  Map<String, InputValue> inputs, {
  int sampleCount = samples,
}) {
  test(label, () {
    final analytic = solveFormula(formula, unknown, inputs).uncertainty;
    final random = math.Random(42);
    double normal() {
      // Box–Muller.
      final u1 = 1 - random.nextDouble();
      final u2 = random.nextDouble();
      return math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * u2);
    }

    final outputs = <double>[];
    for (var i = 0; i < sampleCount; i++) {
      final drawn = {
        for (final e in inputs.entries)
          e.key: InputValue(
            e.value.value + e.value.uncertainty * normal(),
            unit: e.value.unit,
          ),
      };
      outputs.add(solveFormula(formula, unknown, drawn).value);
    }
    final empirical = _std(outputs);
    expect(
      analytic,
      closeTo(empirical, empirical * 0.03),
      reason: 'analytic $analytic vs Monte Carlo $empirical',
    );
  });
}

void main() {
  verify(
    'Reynolds number',
    Formula.parse(
      name: 'Re',
      source: 'Re = rho * v * D / mu',
      variables: const [
        VariableSpec(symbol: 'Re', unit: '1'),
        VariableSpec(symbol: 'rho', unit: 'kg/m3'),
        VariableSpec(symbol: 'v', unit: 'm/s'),
        VariableSpec(symbol: 'D', unit: 'm'),
        VariableSpec(symbol: 'mu', unit: 'Pa*s'),
      ],
    ),
    'Re',
    const {
      'rho': InputValue(998, uncertainty: 2),
      'v': InputValue(2, uncertainty: 0.02),
      'D': InputValue(0.05, uncertainty: 0.0002),
      'mu': InputValue(0.001, uncertainty: 0.00001),
    },
  );

  verify(
    'repeated variable: x appears twice',
    Formula.parse(
      name: 'square',
      source: 'y = x * x + x',
      variables: const [
        VariableSpec(symbol: 'y', unit: '1'),
        VariableSpec(symbol: 'x', unit: '1'),
      ],
    ),
    'y',
    const {'x': InputValue(3, uncertainty: 0.03)},
  );

  verify(
    'logarithm and exponential',
    Formula.parse(
      name: 'Arrhenius',
      source: 'k = A * exp(-Ea / (R * T))',
      variables: const [
        VariableSpec(symbol: 'k', unit: 's^-1'),
        VariableSpec(symbol: 'A', unit: 's^-1'),
        VariableSpec(symbol: 'Ea', unit: 'J/mol'),
        VariableSpec(symbol: 'T', unit: 'K'),
      ],
    ),
    'k',
    const {
      'A': InputValue(1e10, uncertainty: 5e7),
      'Ea': InputValue(50000, uncertainty: 250),
      'T': InputValue(350, uncertainty: 1),
    },
  );

  verify(
    'temperature entered in degrees Celsius',
    Formula.parse(
      name: 'Ideal gas',
      source: 'P * V = n * R * T',
      variables: const [
        VariableSpec(symbol: 'P', unit: 'Pa'),
        VariableSpec(symbol: 'V', unit: 'm3'),
        VariableSpec(symbol: 'n', unit: 'mol'),
        VariableSpec(symbol: 'T', unit: 'K'),
      ],
    ),
    'P',
    const {
      'V': InputValue(0.0224, uncertainty: 0.0001),
      'n': InputValue(1, uncertainty: 0.005),
      'T': InputValue(25, uncertainty: 0.5, unit: '°C'),
    },
  );

  verify(
    'implicit equation solved numerically (Colebrook)',
    Formula.parse(
      name: 'Colebrook',
      source: '1/sqrt(f) = -2 * log10(eps/(3.7*D) + 2.51/(Re*sqrt(f)))',
      variables: const [
        VariableSpec(symbol: 'f', unit: '1', defaultValue: 0.02),
        VariableSpec(symbol: 'eps', unit: 'm'),
        VariableSpec(symbol: 'D', unit: 'm'),
        VariableSpec(symbol: 'Re', unit: '1'),
      ],
    ),
    'f',
    const {
      'eps': InputValue(4.5e-5, uncertainty: 4.5e-7),
      'D': InputValue(0.1, uncertainty: 0.0005),
      'Re': InputValue(1e5, uncertainty: 1000),
    },
    // Each sample runs a numeric solve; fewer samples keep the suite fast
    // while sampling error (about 0.5% here) stays well inside 3%.
    sampleCount: 20000,
  );
}
```

- [ ] **Step 2: Run it**

Run: `cd packages/chemcal_engine && dart test test/monte_carlo_test.dart`
Expected: all PASS. If a case fails, the propagation code is wrong. Do not widen the tolerance. Find the derivative rule responsible.

- [ ] **Step 3: Commit**

```bash
git add -A
git commit -m "test(engine): verify propagated uncertainty against Monte Carlo"
```

---

## Task 16: Public API and end-to-end tests

**Files:**
- Modify: `packages/chemcal_engine/lib/chemcal_engine.dart` (final export list)
- Create: `packages/chemcal_engine/README.md`
- Test: `packages/chemcal_engine/test/end_to_end_test.dart`

**Interfaces:**
- Consumes: everything
- Produces: the stable surface Plan 2 builds on. Plan 2 imports only `package:chemcal_engine/chemcal_engine.dart`.

- [ ] **Step 1: Write the end-to-end test**

`packages/chemcal_engine/test/end_to_end_test.dart`:
```dart
import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

void main() {
  test('an engineer computes a pipe Reynolds number in field units', () {
    final f = Formula.parse(
      name: 'Reynolds number',
      source: 'Re = rho * v * D / mu',
      variables: const [
        VariableSpec(symbol: 'Re', unit: '1'),
        VariableSpec(symbol: 'rho', unit: 'kg/m3'),
        VariableSpec(symbol: 'v', unit: 'm/s'),
        VariableSpec(symbol: 'D', unit: 'm'),
        VariableSpec(symbol: 'mu', unit: 'Pa*s'),
      ],
    );
    final r = solveFormula(f, 'Re', const {
      'rho': InputValue(998),
      'v': InputValue(2),
      'D': InputValue(50, unit: 'mm'),
      'mu': InputValue(1, unit: 'cP'),
    });
    expect(r.value, closeTo(99800, 1e-6));
  });

  test('the same formula solved backwards for pipe diameter', () {
    final f = Formula.parse(
      name: 'Reynolds number',
      source: 'Re = rho * v * D / mu',
      variables: const [
        VariableSpec(symbol: 'Re', unit: '1'),
        VariableSpec(symbol: 'rho', unit: 'kg/m3'),
        VariableSpec(symbol: 'v', unit: 'm/s'),
        VariableSpec(symbol: 'D', unit: 'm'),
        VariableSpec(symbol: 'mu', unit: 'Pa*s'),
      ],
    );
    final r = solveFormula(
      f,
      'D',
      const {
        'Re': InputValue(99800),
        'rho': InputValue(998),
        'v': InputValue(2),
        'mu': InputValue(1, unit: 'cP'),
      },
      outputUnit: 'mm',
    );
    expect(r.value, closeTo(50, 1e-9));
    expect(r.unit.symbol, 'mm');
  });

  test('a stoichiometry calculation with molar mass and uncertainty', () {
    final f = Formula.parse(
      name: 'Grams of sulfuric acid',
      source: 'm = n * MW("H2SO4")',
      variables: const [
        VariableSpec(symbol: 'm', unit: 'g'),
        VariableSpec(symbol: 'n', unit: 'mol'),
      ],
    );
    final r = solveFormula(f, 'm', const {
      'n': InputValue(0.5, uncertainty: 0.001),
    });
    expect(r.value, closeTo(49.036, 1e-3));
    // Dominated by the 0.2% on n.
    expect(r.uncertainty, closeTo(0.0981, 2e-3));
  });

  test('errors carry messages a user can act on', () {
    try {
      Formula.parse(
        name: 'Typo',
        source: 'Re = rho * v * D / muu',
        variables: const [
          VariableSpec(symbol: 'Re', unit: '1'),
          VariableSpec(symbol: 'rho', unit: 'kg/m3'),
          VariableSpec(symbol: 'v', unit: 'm/s'),
          VariableSpec(symbol: 'D', unit: 'm'),
          VariableSpec(symbol: 'mu', unit: 'Pa*s'),
        ],
      );
      fail('should have thrown');
    } on ChemCalError catch (e) {
      expect(e.message, contains('muu'));
    }
  });
}
```

- [ ] **Step 2: Run it**

Run: `cd packages/chemcal_engine && dart test test/end_to_end_test.dart`
Expected: all PASS. If not, the failure points at an integration gap between tasks. Fix it in the task that owns the code.

- [ ] **Step 3: Finalise the barrel**

`packages/chemcal_engine/lib/chemcal_engine.dart` must export, in this order:
```dart
/// Dimensional and uncertainty-aware evaluation engine for ChemCal.
library;

export 'src/brent.dart';
export 'src/chemical_formula.dart';
export 'src/constants.dart';
export 'src/dimension.dart';
export 'src/element.dart';
export 'src/element_table.dart';
export 'src/errors.dart';
export 'src/expr/ast.dart';
export 'src/expr/evaluator.dart';
export 'src/expr/lexer.dart' show Token, TokenKind, tokenize;
export 'src/expr/parser.dart';
export 'src/formula.dart';
export 'src/gradient.dart';
export 'src/isolate.dart';
export 'src/molar_mass.dart';
export 'src/quantity.dart';
export 'src/quantity_math.dart';
export 'src/solve.dart';
export 'src/unit.dart';
export 'src/unit_expression.dart';
export 'src/unit_registry.dart';
```

- [ ] **Step 4: Write the package README**

`packages/chemcal_engine/README.md`, covering: what the engine does; the three facts a caller must know (values are SI internally, inputs are assumed independent, affine units only convert at the edges); a minimal `Formula.parse` + `solveFormula` example; and the data sources (CIAAW 2021, CODATA 2022).

- [ ] **Step 5: Run everything**

Run: `cd packages/chemcal_engine && dart format --set-exit-if-changed . && dart analyze && dart test`
Expected: formatter clean, `No issues found!`, all tests PASS.

- [ ] **Step 6: Commit**

```bash
git add -A
git commit -m "feat(engine): finalise public API, README and end-to-end tests"
```

---

## Plan 1 complete

At this point `chemcal_engine` is a tested, standalone library. Plan 2 (app shell and calculator) builds on its public surface only.
