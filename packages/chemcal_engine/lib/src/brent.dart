import 'dart:math' as math;

import 'errors.dart';

/// Brent's method: bisection's guarantee with inverse-quadratic speed.
///
/// [a] and [b] must bracket a sign change. Throws [SolverError] rather
/// than returning an untrustworthy value.
///
/// The stopping tolerance is relative to the root, with a floor scaled to
/// the bracket, so a root of 1e-11 (a concentration or mass in SI units)
/// is found as precisely as a root of 1e3.
double brent(
  double Function(double) f,
  double a,
  double b, {
  double relativeTolerance = 1e-13,
  int maxIterations = 300,
}) {
  final floor = math.max(a.abs(), b.abs()) * 1e-15 + 1e-300;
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
    final tol =
        (2 * 2.220446049250313e-16 + relativeTolerance) * b.abs() + floor;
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

/// Every sign change of [f] on a geometric grid around [guess], nearest
/// to the guess first: the guess's own sign side, then the opposite side,
/// then zero itself. Points where [f] throws a [ChemCalError] or is not
/// finite are skipped, so a domain boundary such as ln(0) does not stop
/// the search.
///
/// A sign change is not necessarily a root: it may straddle a pole. The
/// caller checks each candidate and moves on to the next when it is not.
List<(double, double)> bracketCandidates(
  double Function(double) f,
  double guess,
) {
  final start = guess == 0 || !guess.isFinite ? 1.0 : guess.abs();

  double? safe(double x) {
    try {
      final y = f(x);
      return y.isFinite ? y : null;
    } on ChemCalError {
      return null;
    }
  }

  final out = <(double, double)>[];
  for (final sign in guess < 0 ? const [-1.0, 1.0] : const [1.0, -1.0]) {
    final points = <double>[
      for (var k = -60; k <= 60; k++) sign * start * math.pow(2.0, k / 2),
    ]..sort();
    final values = [for (final x in points) safe(x)];
    final order = List<int>.generate(points.length - 1, (i) => i)
      ..sort((i, j) => (points[i] - sign * start)
          .abs()
          .compareTo((points[j] - sign * start).abs()));
    for (final i in order) {
      final y0 = values[i];
      final y1 = values[i + 1];
      if (y0 == null && y1 == null) continue;
      if (y0 == null || y1 == null) {
        // One end is a pole or outside the domain (1 - X = 0 at X = 1, ln
        // of a negative number). A root may sit between the valid end and
        // that boundary, so probe towards it rather than skip the interval.
        final from = y0 == null ? points[i + 1] : points[i];
        final to = y0 == null ? points[i] : points[i + 1];
        final bracket = _probeTowards(safe, from, to);
        if (bracket != null) out.add(bracket);
        continue;
      }
      if (y0 == 0) {
        out.add((points[i], points[i]));
      } else if (y0.sign != y1.sign && y1 != 0) {
        out.add((points[i], points[i + 1]));
      }
    }
  }
  if (safe(0) == 0) out.add((0, 0));
  return out;
}

/// Walks from [from] (where [f] is valid) towards [to] (where it is not) at
/// points `from + (to - from)(1 - 2^-k)`, returning the first pair of
/// consecutive valid samples that change sign. Null when none does before
/// the samples become indistinguishable from [to].
(double, double)? _probeTowards(
  double? Function(double) f,
  double from,
  double to,
) {
  var previousX = from;
  var previousY = f(from);
  if (previousY == null) return null;
  for (var k = 1; k <= 52; k++) {
    final x = from + (to - from) * (1 - math.pow(2.0, -k));
    if (x == previousX || x == to) break;
    final y = f(x);
    if (y == null) continue;
    if (y == 0) return (x, x);
    if (y.sign != previousY!.sign) {
      return previousX < x ? (previousX, x) : (x, previousX);
    }
    previousX = x;
    previousY = y;
  }
  return null;
}

/// The nearest bracket from [bracketCandidates], or a [SolverError] when
/// the equation never changes sign over the searched range.
(double, double) findBracket(double Function(double) f, double guess) {
  final candidates = bracketCandidates(f, guess);
  if (candidates.isEmpty) {
    throw const SolverError(
      'no solution was found: the equation never changes sign over the '
      'searched range',
    );
  }
  return candidates.first;
}
