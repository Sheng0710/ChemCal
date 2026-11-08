import 'package:meta/meta.dart';

/// How an element's atomic weight was arrived at.
///
/// The distinction is shown in the UI: a conventional value from a
/// longest-lived isotope is not the same kind of number as a measured
/// standard atomic weight, and an engineer reading a molar mass should be
/// able to tell which they have.
enum ElementWeightKind {
  /// A single published value with a stated uncertainty.
  measured,

  /// Published as an interval because natural isotopic composition
  /// varies. The weight is the CIAAW conventional value; the uncertainty
  /// reaches the farther end of the published interval, so it covers every
  /// natural material even where the rounded conventional value sits just
  /// outside the interval.
  interval,

  /// No stable nuclide and no standard atomic weight. The weight is the
  /// mass number of the longest-lived isotope and carries no uncertainty
  /// because it is conventional rather than measured.
  longestLivedIsotope,
}

@immutable
class ChemicalElement {
  const ChemicalElement({
    required this.atomicNumber,
    required this.symbol,
    required this.name,
    required this.atomicWeight,
    required this.atomicWeightUncertainty,
    required this.weightKind,
  });

  final int atomicNumber;
  final String symbol;
  final String name;

  /// Standard atomic weight in g/mol (dimensionless relative mass
  /// numerically equal to g/mol).
  final double atomicWeight;

  /// Standard uncertainty of [atomicWeight], in the same units.
  final double atomicWeightUncertainty;

  final ElementWeightKind weightKind;

  @override
  String toString() => '$symbol ($name, Z=$atomicNumber)';
}
