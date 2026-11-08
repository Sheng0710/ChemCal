import 'dart:math' as math;

import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

void main() {
  double gPerMol(String s) =>
      molarMassGramsPerMole(ChemicalFormula.parse(s));

  group('molar mass against CIAAW 2021 weights', () {
    // Values computed from the 2021 standard atomic weights. They differ
    // in the third decimal from older textbook tables, which used the
    // pre-2009 values; the current table is the authority here.
    const expected = <String, double>{
      'H2O': 18.015,
      'H2SO4': 98.072,
      'Ca(OH)2': 74.092,
      'C6H12O6': 180.156,
      'NaCl': 58.44,
      'CuSO4·5H2O': 249.677,
      'KAl(SO4)2·12H2O': 474.372,
      'CH4': 16.043,
      'CO2': 44.009,
      'NH3': 17.031,
    };
    expected.forEach((formula, mass) {
      test(formula, () {
        expect(gPerMol(formula), closeTo(mass, 0.01));
      });
    });
  });

  test('result is in SI base units, kg/mol, with the right dimension', () {
    final m = molarMass(ChemicalFormula.parse('H2O'));
    expect(m.value, closeTo(0.018015, 1e-7));
    expect(m.dimension, molarMassDimension);
    expect(m.dimension, Dimension.mass / Dimension.amount);
  });

  group('uncertainty', () {
    test('a repeated element contributes once, scaled by its count', () {
      // H2O: u = sqrt((2*u_H)^2 + u_O^2). Treating the two hydrogens as
      // independent would give sqrt(2*u_H^2 + u_O^2), which understates it.
      final uH = elementBySymbol('H').atomicWeightUncertainty;
      final uO = elementBySymbol('O').atomicWeightUncertainty;
      final expected = math.sqrt(math.pow(2 * uH, 2) + math.pow(uO, 2));
      final m = molarMass(ChemicalFormula.parse('H2O'));
      // convert kg/mol back to g/mol for comparison
      expect(m.standardUncertainty * 1000, closeTo(expected, 1e-9));
    });

    test('the understated independent-atoms value is NOT what we produce', () {
      final uH = elementBySymbol('H').atomicWeightUncertainty;
      final uO = elementBySymbol('O').atomicWeightUncertainty;
      final wrong = math.sqrt(2 * math.pow(uH, 2) + math.pow(uO, 2));
      final m = molarMass(ChemicalFormula.parse('H2O'));
      expect(m.standardUncertainty * 1000, isNot(closeTo(wrong, 1e-6)));
    });

    test('a hydrate aggregates across segments, not within them only', () {
      // CuSO4·5H2O has 9 oxygen atoms in total; the uncertainty must use
      // a coefficient of 9, not 4 and 5 added in quadrature.
      final m = molarMass(ChemicalFormula.parse('CuSO4·5H2O'));
      final uO = elementBySymbol('O').atomicWeightUncertainty;
      final uH = elementBySymbol('H').atomicWeightUncertainty;
      final uS = elementBySymbol('S').atomicWeightUncertainty;
      final uCu = elementBySymbol('Cu').atomicWeightUncertainty;
      final expected = math.sqrt(
        math.pow(9 * uO, 2) +
            math.pow(10 * uH, 2) +
            math.pow(1 * uS, 2) +
            math.pow(1 * uCu, 2),
      );
      expect(m.standardUncertainty * 1000, closeTo(expected, 1e-9));
    });

    test('a species of only flagged elements has zero uncertainty', () {
      // Tc has no standard atomic weight, so its conventional value
      // carries no uncertainty. Reporting a fabricated one would be worse
      // than reporting none.
      final m = molarMass(ChemicalFormula.parse('Tc'));
      expect(m.standardUncertainty, 0.0);
    });

    test('element uncertainties combine with variable uncertainties', () {
      // n * MW: the element contribution and the variable contribution
      // must both appear, which requires their gradient ids not to clash.
      final n = Quantity.input(
        value: 0.5,
        dimension: Dimension.amount,
        id: 1,
        standardUncertainty: 0.001,
      );
      final mass = n * molarMass(ChemicalFormula.parse('H2SO4'));
      expect(mass.dimension, Dimension.mass);
      expect(mass.value, closeTo(0.5 * 0.098072, 1e-6));
      // relative uncertainty is dominated by n at 0.2%
      expect(mass.relativeUncertainty, closeTo(0.002, 2e-5));
    });

    test('element gradient ids are negative so they cannot clash', () {
      expect(elementGradientId(1), lessThan(0));
      expect(elementGradientId(92), lessThan(0));
      expect(elementGradientId(1), isNot(elementGradientId(2)));
    });
  });

  group('mass fractions', () {
    test('water is 11.19% hydrogen by mass', () {
      final fractions = massFractions(ChemicalFormula.parse('H2O'));
      expect(fractions['H'], closeTo(0.1119, 1e-4));
      expect(fractions['O'], closeTo(0.8881, 1e-4));
    });

    test('fractions sum to one', () {
      for (final formula in ['H2SO4', 'Ca(OH)2', 'C6H12O6', 'CuSO4·5H2O']) {
        final sum = massFractions(ChemicalFormula.parse(formula))
            .values
            .fold<double>(0, (a, b) => a + b);
        expect(sum, closeTo(1.0, 1e-12), reason: formula);
      }
    });

    test('calcium hydroxide composition matches the handbook', () {
      final fractions = massFractions(ChemicalFormula.parse('Ca(OH)2'));
      expect(fractions['Ca'], closeTo(0.5409, 1e-3));
      expect(fractions['O'], closeTo(0.4319, 1e-3));
      expect(fractions['H'], closeTo(0.0272, 1e-3));
    });
  });
}
