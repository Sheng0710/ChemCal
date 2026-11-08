import 'chemical_formula.dart';
import 'dimension.dart';
import 'element_table.dart';
import 'gradient.dart';
import 'quantity.dart';

/// Dimension of molar mass: mass per amount of substance.
const Dimension molarMassDimension = Dimension(mass: 2, amount: -2);

/// Molar mass of the electron in g/mol: CODATA 2022 relative atomic mass
/// of the electron, 5.485 799 090 441(97) × 10^-4. Its uncertainty is
/// negligible beside any atomic weight's and is not propagated.
const double electronMolarMass = 5.485799090441e-4;

/// Gradient id for an element's atomic weight.
///
/// Negative, so that element ids can never collide with the positive ids
/// the expression evaluator assigns to user variables. A collision would
/// silently merge two unrelated uncertainty contributions.
int elementGradientId(int atomicNumber) => -atomicNumber;

/// Molar mass of [formula] in SI base units, kg/mol.
///
/// The composition is already aggregated per element by the parser, so
/// each element contributes exactly one gradient term with its total
/// count as the coefficient. That is what makes the uncertainty correct:
/// the two hydrogens in water are the same measured quantity used twice,
/// not two independent measurements.
///
/// Summation uses Neumaier compensation so that the floating-point error
/// stays at the theoretical floor even for large hydrates.
Quantity molarMass(ChemicalFormula formula) {
  var sum = 0.0;
  var compensation = 0.0;
  var gradient = Gradient.exact();

  for (final entry in formula.composition.entries) {
    final element = elementBySymbol(entry.key);
    final count = entry.value;
    final contribution = element.atomicWeight * count;

    // Neumaier compensated summation.
    final t = sum + contribution;
    if (sum.abs() >= contribution.abs()) {
      compensation += (sum - t) + contribution;
    } else {
      compensation += (contribution - t) + sum;
    }
    sum = t;

    if (element.atomicWeightUncertainty != 0) {
      gradient = Gradient.linear(
        1,
        gradient,
        1,
        Gradient.input(
          elementGradientId(element.atomicNumber),
          element.atomicWeightUncertainty * count,
        ),
      );
    }
  }

  // An ion has gained or lost electrons. Their mass is small but larger
  // than the uncertainty of many atomic weights, so it is included.
  final gramsPerMole = sum + compensation - formula.charge * electronMolarMass;
  // g/mol to kg/mol
  return Quantity(
    value: gramsPerMole * 1e-3,
    dimension: molarMassDimension,
    gradient: gradient.chain(1e-3),
  );
}

/// Molar mass in g/mol, the unit chemists and engineers actually read.
double molarMassGramsPerMole(ChemicalFormula formula) =>
    molarMass(formula).value * 1000;

/// Mass fraction of each element in [formula]; the values sum to 1.
Map<String, double> massFractions(ChemicalFormula formula) {
  final total = molarMass(formula).value;
  if (total == 0) return const <String, double>{};
  return {
    for (final entry in formula.composition.entries)
      entry.key:
          elementBySymbol(entry.key).atomicWeight * entry.value * 1e-3 / total,
  };
}
