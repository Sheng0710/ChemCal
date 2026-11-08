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
  return expr;
}

Equation parseEquation(String source) {
  final parser = _Parser(source);
  final lhs = parser.parseTop();
  parser.expect(TokenKind.equals, '"=" between the two sides');
  final rhs = parser.parseTop();
  parser.expect(TokenKind.end, 'the end of the equation');
  return Equation(lhs, rhs);
}

class _Parser {
  _Parser(String source) : _tokens = tokenize(source) {
    if (_tokens.length == 1) {
      throw const FormulaSyntaxError('the expression is empty');
    }
    // Every node needs at least one token, and no node needs more than a
    // few, so a token count far beyond the node cap is refused before any
    // tree is built.
    if (_tokens.length > 4 * maxExpressionNodes) {
      throw const LimitExceededError(
        'the expression is too long: it has more than $maxExpressionNodes '
        'parts',
      );
    }
  }

  final List<Token> _tokens;
  int _index = 0;
  int _depth = 0;
  int _nodes = 0;

  /// Counts every node as it is built, so the cap holds while parsing
  /// rather than being checked by a recursive walk afterwards: a long flat
  /// sum builds a deep tree without deep recursion, and walking it could
  /// overflow the stack.
  T _node<T extends Expr>(T node) {
    if (++_nodes > maxExpressionNodes) {
      throw const LimitExceededError(
        'the expression has more than $maxExpressionNodes parts',
      );
    }
    return node;
  }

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
      left = _node(Binary(token.text, left, right));
    }
    _depth--;
    return left;
  }

  Expr _parsePrefix() {
    final token = _advance();
    switch (token.kind) {
      case TokenKind.number:
        return _node(NumberLit(token.number!));
      case TokenKind.string:
        return _node(StringLit(token.text));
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
          return _node(Call(token.text, args));
        }
        return _node(VarRef(token.text));
      case TokenKind.lparen:
        final inner = _parse(0);
        expect(TokenKind.rparen,
            '")" to match the "(" at position ${token.position}');
        return inner;
      case TokenKind.minus:
        return _node(Unary('-', _parse(30)));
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
