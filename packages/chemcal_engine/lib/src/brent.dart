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
    throw SolverError(
        'no sign change between $a and $b, so no root is bracketed');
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
