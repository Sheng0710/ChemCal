final RegExp _number = RegExp(r'^[+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?$');

/// A single comma followed by exactly three digits, such as `1,000` or
/// `12,345`: a thousands separator to some people and a decimal comma to
/// others.
/// A leading zero (`0,025`) cannot be a thousands group, so it stays a
/// decimal comma.
final RegExp _ambiguousComma = RegExp(r'^[+-]?[1-9]\d{0,2},\d{3}$');

String _normalise(String text) =>
    text.trim().replaceAll('−', '-').replaceAll(' ', '');

/// True when [text] could mean two numbers a thousand times apart, such as
/// `1,000`. Callers show why the value is not accepted.
bool isAmbiguousNumber(String text) =>
    _ambiguousComma.hasMatch(_normalise(text));

/// Parses a number as a user types it.
///
/// Accepts engineering notation, a leading or trailing point, spaces used
/// as digit grouping, the Unicode minus, and a single comma as the decimal
/// separator when no point is present (European keyboards). Returns null
/// for empty, half-typed or ambiguous text: `1,000` is refused rather than
/// guessed, because reading a thousands separator as a decimal comma gives
/// an answer a thousand times off with nothing on screen to say so.
double? parseUserNumber(String text) {
  var s = _normalise(text);
  if (s.isEmpty || _ambiguousComma.hasMatch(s)) return null;
  if (!s.contains('.') && ','.allMatches(s).length == 1) {
    s = s.replaceAll(',', '.');
  }
  if (!_number.hasMatch(s)) return null;
  final value = double.tryParse(s);
  if (value == null || !value.isFinite) return null;
  return value;
}

const Map<String, String> _superscript = {
  '0': '⁰',
  '1': '¹',
  '2': '²',
  '3': '³',
  '4': '⁴',
  '5': '⁵',
  '6': '⁶',
  '7': '⁷',
  '8': '⁸',
  '9': '⁹',
  '-': '⁻',
};

String _pow10(int exponent, bool plain) => plain
    ? 'e$exponent'
    : ' × 10${exponent.toString().split('').map((c) => _superscript[c]).join()}';

/// [x] rounded to [sig] significant figures, as an integer of digits and
/// the power of ten of its last digit: 98.072 at 4 figures is (9807, -2).
///
/// Built from Dart's correctly rounded decimal conversion rather than
/// multiplying by inexact powers of ten, so a value that rounds up to the
/// next decade (0.996 to 1.0) is placed correctly and nothing underflows,
/// even for subnormal magnitudes.
(int, int) _digits(double x, int sig) {
  final s = x.abs().toStringAsExponential(sig - 1);
  final e = s.indexOf('e');
  final mantissa = int.parse(s.substring(0, e).replaceAll('.', ''));
  final exponent = int.parse(s.substring(e + 1));
  return (x < 0 ? -mantissa : mantissa, exponent - (sig - 1));
}

/// Power of ten of the leading digit of [x], exactly.
int _exponentOf(double x) {
  final s = x.abs().toStringAsExponential();
  return int.parse(s.substring(s.indexOf('e') + 1));
}

/// `digits × 10^-decimals` as fixed-point text; a negative [decimals]
/// appends zeros. Never produces a negative zero.
String _place(int digits, int decimals) {
  var s = digits.abs().toString();
  if (decimals <= 0) {
    s += '0' * -decimals;
  } else {
    if (s.length <= decimals) s = '0' * (decimals - s.length + 1) + s;
    s = '${s.substring(0, s.length - decimals)}.${s.substring(s.length - decimals)}';
  }
  return digits < 0 ? '-$s' : s;
}

String _trimZeros(String s) {
  if (!s.contains('.')) return s;
  s = s.replaceFirst(RegExp(r'0+$'), '');
  return s.endsWith('.') ? s.substring(0, s.length - 1) : s;
}

/// Fixed notation for leading-digit exponents -3..5, i.e. [1e-3, 1e6).
bool _fixed(int exponent) => exponent >= -3 && exponent <= 5;

/// Formats an exact value to [sigFigs] significant figures. Trailing zeros
/// are trimmed unless [keepZeros]: an exact value implies no measurement
/// precision.
String formatValue(
  double x, {
  int sigFigs = 6,
  bool plain = false,
  bool keepZeros = false,
}) {
  if (!x.isFinite) return '—';
  if (x == 0) return '0';
  final (digits, last) = _digits(x, sigFigs);
  final exponent = last + sigFigs - 1;
  String tidy(String s) => keepZeros ? s : _trimZeros(s);
  if (_fixed(exponent)) return tidy(_place(digits, -last));
  return '${tidy(_place(digits, sigFigs - 1))}${_pow10(exponent, plain)}';
}

/// Formats `value ± uncertainty` per GUM convention: the uncertainty to two
/// significant figures, the value rounded to the same decimal place.
String formatWithUncertainty(
  double value,
  double uncertainty, {
  int exactSigFigs = 6,
  bool plain = false,
}) {
  if (!value.isFinite || !uncertainty.isFinite) return '—';
  if (uncertainty <= 0) {
    return formatValue(value, sigFigs: exactSigFigs, plain: plain);
  }
  // Below double resolution the uncertainty cannot be expressed in the
  // value's digits. Show the value at full precision and the uncertainty
  // in parentheses, so `1 ± 1e-20` cannot be read as (1 ± 1)e-20.
  if (value != 0 && uncertainty < value.abs() * 1e-14) {
    return '${formatValue(value, sigFigs: 15, plain: plain, keepZeros: true)} ± '
        '(${formatValue(uncertainty, sigFigs: 2, plain: plain)})';
  }

  final (u, place) = _digits(uncertainty, 2);
  final v = _roundToPlace(value, place);
  final reference = v.abs() > u ? v.abs() : u;
  final exponent = reference.toString().length - 1 + place;

  if (_fixed(exponent) && -place <= 12) {
    return '${_place(v, -place)} ± ${_place(u, -place)}';
  }
  final decimals = exponent - place;
  return '(${_place(v, decimals)} ± ${_place(u, decimals)})${_pow10(exponent, plain)}';
}

/// [value] as an integer count of `10^place`, correctly rounded.
int _roundToPlace(double value, int place) {
  if (value == 0) return 0;
  final significant = _exponentOf(value) - place + 1;
  if (significant >= 1) {
    final (digits, last) = _digits(value, significant);
    // Rounding may carry into a new decade, leaving `last` one above place.
    var result = digits;
    for (var i = place; i < last; i++) {
      result *= 10;
    }
    return result;
  }
  if (significant == 0) {
    // |value| is in [10^(place-1), 10^place): it rounds to one unit of the
    // place if its leading digit is 5 or more, judged without rounding.
    final leading = value.abs().toStringAsExponential(15).codeUnitAt(0) - 0x30;
    return leading >= 5 ? (value < 0 ? -1 : 1) : 0;
  }
  return 0;
}
