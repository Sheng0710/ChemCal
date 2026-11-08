import 'dart:collection';
import 'dart:math' as math;

import 'package:meta/meta.dart';

/// Forward-mode automatic differentiation state for uncertainty propagation.
///
/// Each entry maps an independent input's id to `(dy/dx_i) * u(x_i)` — the
/// partial derivative of this value with respect to that input, already
/// multiplied by the input's standard uncertainty. The combined standard
/// uncertainty is the root sum of squares of the terms, which is the GUM
/// first-order expression:
///
///     u_c(y)^2 = SUM_i (dy/dx_i)^2 * u(x_i)^2
///
/// Keeping the terms per input — rather than applying error rules per
/// operation — is what makes repeated variables correct. For `z = x + x`
/// the terms combine to `2*u(x)`; a per-operation rule would wrongly
/// report `u(x)*sqrt(2)`.
///
/// Id convention: 0 is the solver's unknown, positive ids are user inputs,
/// negative ids are element atomic weights. Inputs are assumed mutually
/// independent; correlated inputs are not modelled.
@immutable
class Gradient {
  Gradient._(Map<int, double> terms)
      : terms = UnmodifiableMapView<int, double>(terms);

  /// A value with no uncertainty, such as an SI-exact constant.
  factory Gradient.exact() => _exact;

  /// An independent input with the given [standardUncertainty].
  factory Gradient.input(int id, double standardUncertainty) {
    if (standardUncertainty == 0) return _exact;
    return Gradient._({id: standardUncertainty});
  }

  /// `ca * a + cb * b`, the general linear combination behind every
  /// two-operand rule.
  factory Gradient.linear(double ca, Gradient a, double cb, Gradient b) {
    if (a.isExact && b.isExact) return _exact;
    final out = <int, double>{};
    if (ca != 0) {
      for (final entry in a.terms.entries) {
        out[entry.key] = entry.value * ca;
      }
    }
    if (cb != 0) {
      for (final entry in b.terms.entries) {
        out[entry.key] = (out[entry.key] ?? 0) + entry.value * cb;
      }
    }
    out.removeWhere((_, value) => value == 0);
    if (out.isEmpty) return _exact;
    return Gradient._(out);
  }

  /// Builds a gradient from explicit terms, dropping zeros. Used by the
  /// solver to assemble implicit-function-theorem terms.
  factory Gradient.fromTerms(Map<int, double> terms) {
    final out = Map<int, double>.of(terms)..removeWhere((_, v) => v == 0);
    if (out.isEmpty) return _exact;
    return Gradient._(out);
  }

  static final Gradient _exact = Gradient._(<int, double>{});

  final Map<int, double> terms;

  /// Applies the chain rule for a single-argument function whose
  /// derivative at this point is [derivative].
  Gradient chain(double derivative) {
    if (isExact || derivative == 0) return _exact;
    return Gradient._({
      for (final entry in terms.entries) entry.key: entry.value * derivative,
    });
  }

  bool get isExact => terms.isEmpty;

  /// Combined standard uncertainty, GUM first order.
  double get standardUncertainty {
    if (terms.isEmpty) return 0;
    var sum = 0.0;
    for (final term in terms.values) {
      sum += term * term;
    }
    return math.sqrt(sum);
  }

  @override
  String toString() => 'Gradient(u=$standardUncertainty, n=${terms.length})';
}
