import 'dart:collection';

import 'package:meta/meta.dart';

import 'element_table.dart';
import 'errors.dart';

/// Maximum nesting depth and maximum subscript, so a malformed or hostile
/// formula cannot exhaust the stack or overflow a count.
const int _maxDepth = 16;
const int _maxCount = 1000000;

/// A parsed chemical species: its element composition and net charge.
///
/// Composition is accumulated per element across the whole formula, so
/// `CH3COOH` yields `{C: 2, H: 4, O: 2}`. Aggregating here rather than
/// later is what lets molar-mass uncertainty treat the four hydrogens as
/// one four-times contribution instead of four independent ones.
@immutable
class ChemicalFormula {
  ChemicalFormula._({
    required this.source,
    required Map<String, int> composition,
    required this.charge,
  }) : composition = UnmodifiableMapView(composition);

  factory ChemicalFormula.parse(String source) {
    final parser = _FormulaParser(source);
    return parser.parse();
  }

  /// The text the user typed, kept verbatim for display.
  final String source;

  /// Element symbol to total atom count.
  final Map<String, int> composition;

  /// Net charge; zero for a neutral species.
  final int charge;

  int atomCount(String symbol) => composition[symbol] ?? 0;

  int get totalAtoms =>
      composition.values.fold<int>(0, (sum, count) => sum + count);

  /// Composition in Hill order: carbon, then hydrogen, then the remaining
  /// elements alphabetically. This is the conventional way to write a
  /// formula so that two spellings of the same species compare equal.
  String get normalised {
    final symbols = composition.keys.toList()..sort();
    final ordered = <String>[
      if (composition.containsKey('C')) 'C',
      if (composition.containsKey('H')) 'H',
      ...symbols.where((s) => s != 'C' && s != 'H'),
    ];
    final buffer = StringBuffer();
    for (final symbol in ordered) {
      buffer.write(symbol);
      final count = composition[symbol]!;
      if (count != 1) buffer.write(count);
    }
    return buffer.toString();
  }

  @override
  String toString() =>
      'ChemicalFormula($source -> $normalised, charge $charge)';
}

class _FormulaParser {
  _FormulaParser(this._source);

  final String _source;
  int _pos = 0;
  int _depth = 0;

  bool get _atEnd => _pos >= _source.length;
  String _peek() => _source[_pos];

  ChemicalFormula parse() {
    final trimmed = _source.trim();
    if (trimmed.isEmpty) {
      throw const FormulaSyntaxError('the formula is empty');
    }

    final totals = <String, int>{};
    var charge = 0;

    // Hydrate segments, each optionally prefixed by a multiplier.
    while (true) {
      final segmentStart = _pos;
      final segment = _parseHydrateSegment();
      if (segment.isEmpty) {
        // `·H2O`, `H2O·`, `H2O..H2O` and `CuSO4·5` all have a hydrate
        // segment with no elements. Accepting them would silently drop a
        // multiplier or a typo from the molar mass.
        throw FormulaSyntaxError(
          'expected an element or group at position $segmentStart in '
          '"$_source"',
        );
      }
      segment.forEach((symbol, count) {
        totals[symbol] = (totals[symbol] ?? 0) + count;
      });
      _skipSpace();
      if (_atEnd) break;
      final c = _peek();
      if (c == '·' || c == '*' || c == '.') {
        _pos++;
        continue;
      }
      break;
    }

    charge = _parseTrailingCharge();

    _skipSpace();
    if (!_atEnd) {
      throw FormulaSyntaxError(
        'unexpected "${_peek()}" at position $_pos in "$_source"',
      );
    }
    if (totals.isEmpty) {
      throw const FormulaSyntaxError('the formula contains no elements');
    }

    return ChemicalFormula._(
      source: _source,
      composition: totals,
      charge: charge,
    );
  }

  /// A hydrate segment: an optional leading multiplier followed by groups.
  /// The leading multiplier is only legal after a separator, so a bare
  /// `2H2O` is rejected — accepting it would silently scale a molar mass.
  Map<String, int> _parseHydrateSegment() {
    _skipSpace();
    var multiplier = 1;
    final isFirstSegment =
        _pos == 0 || _source.substring(0, _pos).trim().isEmpty;
    if (!_atEnd && _isDigit(_peek())) {
      if (isFirstSegment) {
        throw FormulaSyntaxError(
          'a formula cannot start with the number at position $_pos in '
          '"$_source"; a leading multiplier is only valid after a hydrate '
          'separator such as ·',
        );
      }
      multiplier = _readCount();
    }

    final groups = _parseGroupSequence();
    if (multiplier == 1) return groups;
    return {
      for (final entry in groups.entries)
        entry.key: _checkedMultiply(entry.value, multiplier),
    };
  }

  Map<String, int> _parseGroupSequence() {
    final totals = <String, int>{};
    var sawAny = false;
    while (!_atEnd) {
      final c = _peek();
      if (c == '(' || c == '[') {
        final closing = c == '(' ? ')' : ']';
        _pos++;
        _depth++;
        if (_depth > _maxDepth) {
          throw LimitExceededError(
            'the formula nests more than $_maxDepth levels deep',
          );
        }
        final inner = _parseGroupSequence();
        if (_atEnd || _peek() != closing) {
          throw FormulaSyntaxError(
            'missing "$closing" for the group opened before position $_pos '
            'in "$_source"',
          );
        }
        _pos++;
        _depth--;
        if (inner.isEmpty) {
          throw FormulaSyntaxError(
            'the group ending at position $_pos in "$_source" is empty',
          );
        }
        final count = _atEnd || !_isDigit(_peek()) ? 1 : _readCount();
        inner.forEach((symbol, n) {
          totals[symbol] = (totals[symbol] ?? 0) + _checkedMultiply(n, count);
        });
        sawAny = true;
        continue;
      }
      if (c == ')' || c == ']') break;
      if (c == '·' || c == '*' || c == '.') break;
      if (c == '^' || c == '+' || c == '-') break;
      if (_isUpper(c)) {
        final symbol = _readElementSymbol();
        final count = _atEnd || !_isDigit(_peek()) ? 1 : _readCount();
        totals[symbol] = (totals[symbol] ?? 0) + count;
        sawAny = true;
        continue;
      }
      throw FormulaSyntaxError(
        'unexpected "$c" at position $_pos in "$_source"',
      );
    }
    if (!sawAny) return <String, int>{};
    return totals;
  }

  String _readElementSymbol() {
    final start = _pos;
    _pos++; // the uppercase letter
    if (!_atEnd && _isLower(_peek())) {
      _pos++;
    }
    final symbol = _source.substring(start, _pos);
    if (tryElementBySymbol(symbol) != null) return symbol;
    // No fallback to a one-letter reading: the second letter is lowercase,
    // and a lowercase letter is never an element on its own, so `Hx` is
    // reported whole rather than as hydrogen plus a stray "x".
    throw UnknownElementError(
      'unknown element "$symbol" at position $start in "$_source"',
    );
  }

  int _readCount() {
    final start = _pos;
    while (!_atEnd && _isDigit(_peek())) {
      _pos++;
    }
    final text = _source.substring(start, _pos);
    final value = int.tryParse(text);
    if (value == null) {
      throw FormulaSyntaxError(
        'cannot read the number "$text" at position $start in "$_source"',
      );
    }
    if (value == 0) {
      throw FormulaSyntaxError(
        'a subscript cannot be zero, at position $start in "$_source"',
      );
    }
    if (value > _maxCount) {
      throw LimitExceededError(
        'the subscript $value at position $start exceeds the maximum '
        '$_maxCount',
      );
    }
    return value;
  }

  int _parseTrailingCharge() {
    _skipSpace();
    if (_atEnd) return 0;
    var magnitude = 1;
    if (_peek() == '^') {
      _pos++;
      if (!_atEnd && _isDigit(_peek())) {
        magnitude = _readCount();
      }
      if (_atEnd || (_peek() != '+' && _peek() != '-')) {
        throw FormulaSyntaxError(
          'a charge must end in + or -, at position $_pos in "$_source"',
        );
      }
      final sign = _peek() == '-' ? -1 : 1;
      _pos++;
      return sign * magnitude;
    }
    if (_peek() == '+' || _peek() == '-') {
      if (_pos > 0 && _isDigit(_source[_pos - 1])) {
        _ambiguousCharge();
      }
      final sign = _peek() == '-' ? -1 : 1;
      _pos++;
      if (!_atEnd && _isDigit(_peek())) {
        magnitude = _readCount();
      }
      return sign * magnitude;
    }
    return 0;
  }

  /// `Fe3+` could be iron with charge 3+ or Fe3 with charge 1+, and
  /// `SO42-` could be sulfate 2- or S O42 with charge 1-. Chemistry
  /// convention cannot be read from the text, so the user is asked to say
  /// which, rather than the parser guessing and returning a molar mass that
  /// is off by a factor of three.
  Never _ambiguousCharge() {
    var digitsStart = _pos;
    while (digitsStart > 0 && _isDigit(_source[digitsStart - 1])) {
      digitsStart--;
    }
    final base = _source.substring(0, digitsStart);
    final digits = _source.substring(digitsStart, _pos);
    final sign = _source[_pos];
    throw FormulaSyntaxError(
      'the charge in "$_source" is ambiguous at position $digitsStart: write '
      '$base^$digits$sign for charge $digits$sign, or $base$digits^$sign for '
      '$base$digits with charge 1$sign',
    );
  }

  int _checkedMultiply(int a, int b) {
    final product = a * b;
    if (product > _maxCount) {
      throw LimitExceededError(
        'the atom count $product in "$_source" exceeds the maximum $_maxCount',
      );
    }
    return product;
  }

  void _skipSpace() {
    while (!_atEnd && _source[_pos] == ' ') {
      _pos++;
    }
  }

  static bool _isDigit(String c) {
    final code = c.codeUnitAt(0);
    return code >= 0x30 && code <= 0x39;
  }

  static bool _isUpper(String c) {
    final code = c.codeUnitAt(0);
    return code >= 0x41 && code <= 0x5A;
  }

  static bool _isLower(String c) {
    final code = c.codeUnitAt(0);
    return code >= 0x61 && code <= 0x7A;
  }
}
