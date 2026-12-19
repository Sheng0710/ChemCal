import 'errors.dart';
import 'unit.dart';
import 'unit_registry.dart';

/// Parses a compound unit expression such as `kg/m3`, `Pa*s` or
/// `kJ/(kg*K)` into a single [Unit].
///
/// Division is left-associative, so `W/m/K` equals `W/(m*K)` — which is
/// how engineers write thermal conductivity and what they mean by it.
Unit parseUnitExpression(String source, UnitRegistry registry) {
  if (source.length > maxUnitLength) {
    throw UnitError(
      'the unit is too long: it has more than $maxUnitLength characters',
    );
  }
  final parser = _UnitParser(source, registry);
  final unit = parser._parseExpression();
  parser._skipSpace();
  if (!parser._atEnd) {
    throw UnitError(
      'unexpected "${parser._peek()}" at position ${parser._pos} in "$source"',
    );
  }
  return unit;
}

/// Longest unit text accepted. Real units are a few characters; a limit
/// keeps hostile text (from a shared file) cheap to refuse.
const int maxUnitLength = 200;

/// Deepest bracket nesting accepted, so `((((m))))` from a hostile file is
/// refused instead of overflowing the stack.
const int maxUnitNesting = 8;

/// Largest exponent magnitude accepted. Real units stop near the fourth
/// power; the bound keeps dimension exponents far from integer overflow.
const int maxUnitExponent = 12;

class _UnitParser {
  _UnitParser(this._source, this._registry);

  final String _source;
  final UnitRegistry _registry;
  int _pos = 0;
  int _depth = 0;

  bool get _atEnd => _pos >= _source.length;
  String _peek() => _source[_pos];

  void _skipSpace() {
    while (!_atEnd && _source[_pos] == ' ') {
      _pos++;
    }
  }

  Unit _parseExpression() {
    var unit = _parseTerm();
    while (true) {
      _skipSpace();
      if (_atEnd) break;
      final c = _peek();
      if (c == '*' || c == '·' || c == '.') {
        _pos++;
        unit = unit * _parseTerm();
      } else if (c == '/') {
        _pos++;
        unit = unit / _parseTerm();
      } else {
        break;
      }
    }
    return unit;
  }

  Unit _parseTerm() {
    _skipSpace();
    if (_atEnd) {
      throw UnitError('unexpected end of unit expression in "$_source"');
    }
    if (_peek() == '(') {
      if (++_depth > maxUnitNesting) {
        throw UnitError(
          'the unit nests more than $maxUnitNesting brackets deep in "$_source"',
        );
      }
      _pos++;
      final inner = _parseExpression();
      _depth--;
      _skipSpace();
      if (_atEnd || _peek() != ')') {
        throw UnitError('missing ")" in unit expression "$_source"');
      }
      _pos++;
      return _applyExponent(inner);
    }
    if (_peek() == '1' &&
        (_pos + 1 >= _source.length || !_isDigit(_source[_pos + 1]))) {
      _pos++;
      return Unit.one;
    }
    final symbol = _readSymbol();
    final unit = _resolve(symbol);
    return _applyExponent(unit);
  }

  Unit _applyExponent(Unit unit) {
    _skipSpace();
    if (_atEnd) return unit;
    if (_peek() == '^') {
      _pos++;
      return unit.pow(_readExponent());
    }
    // A trailing digit is an exponent: `m3` means `m^3`, which is how
    // engineers type cubic metres.
    if (_isDigit(_peek())) {
      return unit.pow(_readExponent());
    }
    return unit;
  }

  int _readExponent() {
    _skipSpace();
    final start = _pos;
    if (!_atEnd && (_peek() == '-' || _peek() == '+')) _pos++;
    final digitsStart = _pos;
    while (!_atEnd && _isDigit(_peek())) {
      _pos++;
    }
    if (_pos == digitsStart) {
      throw UnitError('missing exponent at position $start in "$_source"');
    }
    final text = _source.substring(start, _pos);
    final value = int.tryParse(text);
    if (value == null || value.abs() > maxUnitExponent) {
      throw UnitError(
        'the exponent $text in "$_source" is too large; units go up to the '
        'power $maxUnitExponent',
      );
    }
    return value;
  }

  String _readSymbol() {
    final start = _pos;
    while (!_atEnd && _isSymbolChar(_peek())) {
      _pos++;
    }
    if (_pos == start) {
      throw UnitError(
        'expected a unit symbol at position $start in "$_source"',
      );
    }
    return _source.substring(start, _pos);
  }

  Unit _resolve(String symbol) {
    final unit = _registry.lookup(symbol);
    if (unit == null) {
      throw UnitError('unknown unit "$symbol" in "$_source"');
    }
    return unit;
  }

  static bool _isDigit(String c) {
    final code = c.codeUnitAt(0);
    return code >= 0x30 && code <= 0x39;
  }

  /// Everything that is not an operator, a bracket, a space or a digit is
  /// part of a symbol. This deliberately admits `°` and `Δ`, so `°C` and
  /// `Δ°C` lex as single symbols.
  static bool _isSymbolChar(String c) {
    if (c == '*' || c == '/' || c == '^' || c == '(' || c == ')' || c == ' ') {
      return false;
    }
    if (c == '·' || c == '.') return false;
    return !_isDigit(c);
  }
}
