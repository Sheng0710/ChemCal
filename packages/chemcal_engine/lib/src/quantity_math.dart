import 'dart:math' as math;

import 'dimension.dart';
import 'errors.dart';
import 'gradient.dart';
import 'quantity.dart';

/// Radians are dimensionless in SI. The unit registry maps `deg` to a
/// factor of pi/180 so degrees convert on entry.
const Dimension angleDimension = Dimension.dimensionless;

void _requireDimensionless(Quantity x, String function) {
  if (!x.dimension.isDimensionless) {
    throw DimensionError(
      'the argument of $function must be dimensionless, but it has dimension '
      '${x.dimension.symbolic}',
    );
  }
}

Quantity _chained(Quantity x, double value, double derivative, String name) =>
    Quantity(
      value: value,
      dimension: Dimension.dimensionless,
      gradient: x.gradient.chain(derivative),
    )..checkFinite(name);

Quantity qSqrt(Quantity x) {
  if (x.value < 0) {
    throw EvaluationError('sqrt of the negative value ${x.value}');
  }
  final root = math.sqrt(x.value);
  if (root == 0 && !x.gradient.isExact) {
    // The slope of sqrt is infinite at zero, so first-order propagation has
    // no answer. Reporting "± 0" would read as an exact value.
    throw const EvaluationError(
      'the uncertainty of sqrt is undefined at zero; the input must be '
      'clearly positive',
    );
  }
  return Quantity(
    value: root,
    dimension: x.dimension.pow(0.5),
    gradient: x.gradient.chain(root == 0 ? 0 : 0.5 / root),
  )..checkFinite('sqrt');
}

Quantity qExp(Quantity x) {
  _requireDimensionless(x, 'exp');
  final value = math.exp(x.value);
  return _chained(x, value, value, 'exp');
}

Quantity qLn(Quantity x) {
  _requireDimensionless(x, 'ln');
  if (x.value <= 0) {
    throw EvaluationError('ln of the non-positive value ${x.value}');
  }
  return _chained(x, math.log(x.value), 1 / x.value, 'ln');
}

Quantity qLog10(Quantity x) {
  _requireDimensionless(x, 'log10');
  if (x.value <= 0) {
    throw EvaluationError('log10 of the non-positive value ${x.value}');
  }
  return _chained(
    x,
    math.log(x.value) / math.ln10,
    1 / (x.value * math.ln10),
    'log10',
  );
}

Quantity qAbs(Quantity x) => Quantity(
      value: x.value.abs(),
      dimension: x.dimension,
      gradient: x.gradient.chain(x.value < 0 ? -1 : 1),
    );

Quantity qSin(Quantity x) {
  _requireDimensionless(x, 'sin');
  return _chained(x, math.sin(x.value), math.cos(x.value), 'sin');
}

Quantity qCos(Quantity x) {
  _requireDimensionless(x, 'cos');
  return _chained(x, math.cos(x.value), -math.sin(x.value), 'cos');
}

Quantity qTan(Quantity x) {
  _requireDimensionless(x, 'tan');
  final c = math.cos(x.value);
  if (c.abs() < 1e-15) {
    throw EvaluationError('tan is undefined at ${x.value}');
  }
  return _chained(x, math.tan(x.value), 1 / (c * c), 'tan');
}

Quantity _inverseTrig(Quantity x, String name, double value, double sign) {
  _requireDimensionless(x, name);
  if (x.value < -1 || x.value > 1) {
    throw EvaluationError(
        '$name requires an argument in [-1, 1], got ${x.value}');
  }
  if (x.value.abs() == 1 && !x.gradient.isExact) {
    throw EvaluationError(
        'the uncertainty of $name is undefined at ${x.value}');
  }
  final derivative =
      x.value.abs() == 1 ? 0.0 : sign / math.sqrt(1 - x.value * x.value);
  return _chained(x, value, derivative, name);
}

Quantity qAsin(Quantity x) =>
    _inverseTrig(x, 'asin', x.value.abs() <= 1 ? math.asin(x.value) : 0, 1);

Quantity qAcos(Quantity x) =>
    _inverseTrig(x, 'acos', x.value.abs() <= 1 ? math.acos(x.value) : 0, -1);

Quantity qAtan(Quantity x) {
  _requireDimensionless(x, 'atan');
  return _chained(x, math.atan(x.value), 1 / (1 + x.value * x.value), 'atan');
}

Quantity qSinh(Quantity x) {
  _requireDimensionless(x, 'sinh');
  final e = math.exp(x.value), em = math.exp(-x.value);
  return _chained(x, (e - em) / 2, (e + em) / 2, 'sinh');
}

Quantity qCosh(Quantity x) {
  _requireDimensionless(x, 'cosh');
  final e = math.exp(x.value), em = math.exp(-x.value);
  return _chained(x, (e + em) / 2, (e - em) / 2, 'cosh');
}

Quantity qTanh(Quantity x) {
  _requireDimensionless(x, 'tanh');
  // Written without exp(2x) so large arguments saturate at ±1 instead of
  // overflowing to NaN.
  final a = x.value.abs();
  final em2 = math.exp(-2 * a);
  final t = (1 - em2) / (1 + em2) * x.value.sign;
  return _chained(x, t, 1 - t * t, 'tanh');
}

void _requireSame(Quantity a, Quantity b, String function) {
  if (a.dimension != b.dimension) {
    throw DimensionError(
      'the arguments of $function must have the same dimension, got '
      '${a.dimension.symbolic} and ${b.dimension.symbolic}',
    );
  }
}

Quantity qMin(Quantity a, Quantity b) {
  _requireSame(a, b, 'min');
  return a.value <= b.value ? a : b;
}

Quantity qMax(Quantity a, Quantity b) {
  _requireSame(a, b, 'max');
  return a.value >= b.value ? a : b;
}

/// Rounding is a step function, so its derivative is zero almost
/// everywhere and the propagated uncertainty is genuinely zero.
Quantity _stepped(Quantity x, double value, String function) {
  _requireDimensionless(x, function);
  return Quantity(
    value: value,
    dimension: Dimension.dimensionless,
    gradient: Gradient.exact(),
  );
}

Quantity qFloor(Quantity x) => _stepped(x, x.value.floorToDouble(), 'floor');
Quantity qCeil(Quantity x) => _stepped(x, x.value.ceilToDouble(), 'ceil');
Quantity qRound(Quantity x) => _stepped(x, x.value.roundToDouble(), 'round');
