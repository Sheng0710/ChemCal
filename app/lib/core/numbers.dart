import 'dart:math' as math;

final RegExp _number = RegExp(r'^[+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?$');

/// Parses a number as a user types it.
///
/// Accepts engineering notation, a leading or trailing point, spaces used
/// as digit grouping, the Unicode minus, and a single comma as the decimal
/// separator when no point is present (European keyboards). Returns null
/// for empty, half-typed or ambiguous text so the caller can show
/// "incomplete" rather than an error while the user is still typing.
double? parseUserNumber(String text) {
  var s = text.trim().replaceAll('−', '-').replaceAll(' ', '');
  if (s.isEmpty) return null;
  if (!s.contains('.') && ','.allMatches(s).length == 1) {
    s = s.replaceAll(',', '.');
  }
  if (!_number.hasMatch(s)) return null;
  final value = double.tryParse(s);
  if (value == null || !value.isFinite) return null;
  return value;
}

const Map<String, String> _superscript = {
  '0': '⁰', '1': '¹', '2': '²', '3': '³', '4': '⁴',
  '5': '⁵', '6': '⁶', '7': '⁷', '8': '⁸', '9': '⁹', '-': '⁻',
};

String _pow10(int exponent, bool plain) => plain
    ? 'e$exponent'
    : ' × 10${exponent.toString().split('').map((c) => _superscript[c]).join()}';

/// Power of ten of the leading digit of [x]. `log10` alone is not enough:
/// `log(1e6) / ln10` is 5.999999999999999 in floating point, which would
/// put 1000000 at exponent 5. The estimate is corrected against exact
/// powers of ten.
int _exponentOf(double x) {
  final a = x.abs();
  var e = (math.log(a) / math.ln10).floor();
  if (a >= math.pow(10.0, e + 1)) e++;
  if (a < math.pow(10.0, e)) e--;
  return e;
}

double _roundToSigFigs(double x, int sigFigs) {
  if (x == 0) return 0;
  final e = _exponentOf(x);
  final scale = math.pow(10.0, sigFigs - 1 - e).toDouble();
  return (x * scale).roundToDouble() / scale;
}

String _trimZeros(String s) {
  if (!s.contains('.')) return s;
  s = s.replaceFirst(RegExp(r'0+$'), '');
  return s.endsWith('.') ? s.substring(0, s.length - 1) : s;
}

bool _fixedRange(double ref) => ref == 0 || (ref >= 1e-3 && ref < 1e6);

/// Formats an exact value to [sigFigs] significant figures, trimming
/// trailing zeros: an exact value implies no measurement precision.
String formatValue(double x, {int sigFigs = 6, bool plain = false}) {
  if (!x.isFinite) return '—';
  if (x == 0) return '0';
  final rounded = _roundToSigFigs(x, sigFigs);
  final e = _exponentOf(rounded);
  if (_fixedRange(rounded.abs())) {
    final decimals = math.max(0, sigFigs - 1 - e);
    return _trimZeros(rounded.toStringAsFixed(math.min(decimals, 20)));
  }
  final mantissa = rounded / math.pow(10.0, e);
  return '${_trimZeros(mantissa.toStringAsFixed(sigFigs - 1))}${_pow10(e, plain)}';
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
  if (uncertainty <= 0) return formatValue(value, sigFigs: exactSigFigs, plain: plain);
  // Below double resolution the uncertainty carries no information that
  // the digits of the value can express.
  if (value != 0 && uncertainty < value.abs() * 1e-14) {
    return '${formatValue(value, sigFigs: 15, plain: plain)} ± '
        '${formatValue(uncertainty, sigFigs: 2, plain: plain)}';
  }

  final u = _roundToSigFigs(uncertainty, 2);
  final place = _exponentOf(u) - 1; // power of ten of u's last digit
  final step = math.pow(10.0, place).toDouble();
  final v = (value / step).roundToDouble() * step;
  final ref = math.max(v.abs(), u);

  if (_fixedRange(ref) && -place <= 12) {
    final decimals = math.max(0, -place);
    return '${v.toStringAsFixed(decimals)} ± ${u.toStringAsFixed(decimals)}';
  }
  final e = _exponentOf(ref);
  final scale = math.pow(10.0, e).toDouble();
  final decimals = math.min(math.max(0, e - place), 20);
  final body = '${(v / scale).toStringAsFixed(decimals)} ± '
      '${(u / scale).toStringAsFixed(decimals)}';
  return '($body)${_pow10(e, plain)}';
}
