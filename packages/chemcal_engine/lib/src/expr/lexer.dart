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
    if (_isDigit(c) ||
        (c == '.' && i + 1 < source.length && _isDigit(source[i + 1]))) {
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
