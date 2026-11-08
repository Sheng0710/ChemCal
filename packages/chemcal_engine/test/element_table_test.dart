import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

void main() {
  test('the table is complete and contiguous from H to Og', () {
    expect(periodicTable.length, 118);
    for (var z = 1; z <= 118; z++) {
      final element = elementByAtomicNumber(z);
      expect(element.atomicNumber, z);
      expect(element.symbol, isNotEmpty);
      expect(element.name, isNotEmpty);
      expect(element.atomicWeight, greaterThan(0));
    }
    expect(elementByAtomicNumber(118).symbol, 'Og');
  });

  test('symbols are unique', () {
    expect(periodicTable.map((e) => e.symbol).toSet().length, 118);
  });

  group('spot values against CIAAW (2021 report, 2024 revisions)', () {
    const expected = <String, double>{
      'H': 1.008,
      'He': 4.002602,
      'C': 12.011,
      'N': 14.007,
      'O': 15.999,
      'Na': 22.98976928,
      'Mg': 24.305,
      'S': 32.06,
      'Cl': 35.45,
      'K': 39.0983,
      'Ca': 40.078,
      'Fe': 55.845,
      'Cu': 63.546,
      'Zn': 65.38,
      'Zr': 91.222, // revised 2024
      'Ag': 107.8682,
      'Gd': 157.249, // revised 2024
      'Lu': 174.96669, // revised 2024
      'Pb': 207.2,
      'U': 238.02891,
    };
    expected.forEach((symbol, weight) {
      test(symbol, () {
        expect(elementBySymbol(symbol).atomicWeight, closeTo(weight, 5e-7));
      });
    });
  });

  group('weight kinds', () {
    test('exactly the fourteen published interval elements are marked', () {
      final interval = periodicTable
          .where((e) => e.weightKind == ElementWeightKind.interval)
          .map((e) => e.symbol)
          .toSet();
      expect(interval, {
        'H', 'Li', 'B', 'C', 'N', 'O', 'Mg', 'Si', 'S', 'Cl', 'Ar', 'Br', //
        'Tl', 'Pb',
      });
    });

    test('an interval uncertainty reaches the farther end of the interval',
        () {
      // H: conventional 1.008 in [1.00784, 1.00811] -> 0.00016
      expect(elementBySymbol('H').atomicWeightUncertainty,
          closeTo(0.00016, 1e-12));
      // O: conventional 15.999 sits just below [15.99903, 15.99977], so
      // half the width (0.00037) would miss the upper end -> 0.00077
      expect(elementBySymbol('O').atomicWeightUncertainty,
          closeTo(0.00077, 1e-12));
      // Tl: conventional 204.38 is outside [204.382, 204.385] -> 0.005
      expect(elementBySymbol('Tl').atomicWeightUncertainty,
          closeTo(0.005, 1e-12));
    });

    test('lead carries its real natural variability', () {
      // [206.14, 207.94]: lead's isotopic composition varies by source.
      final pb = elementBySymbol('Pb');
      expect(pb.weightKind, ElementWeightKind.interval);
      expect(pb.atomicWeightUncertainty, closeTo(1.06, 1e-9));
    });

    test('measured elements carry their published uncertainty', () {
      final he = elementBySymbol('He');
      expect(he.weightKind, ElementWeightKind.measured);
      expect(he.atomicWeightUncertainty, closeTo(2e-6, 1e-15));
      expect(elementBySymbol('Fe').atomicWeightUncertainty,
          closeTo(0.002, 1e-12));
    });

    test('elements with no stable nuclide are flagged, not given a fake u', () {
      for (final symbol in ['Tc', 'Pm', 'Po', 'At', 'Rn', 'Fr', 'Ra', 'Np']) {
        final element = elementBySymbol(symbol);
        expect(element.weightKind, ElementWeightKind.longestLivedIsotope,
            reason: symbol);
        expect(element.atomicWeightUncertainty, 0.0, reason: symbol);
      }
      expect(elementBySymbol('Tc').atomicWeight, 97);
    });

    test('thorium, protactinium and uranium DO have standard weights', () {
      for (final symbol in ['Th', 'Pa', 'U']) {
        expect(elementBySymbol(symbol).weightKind, ElementWeightKind.measured,
            reason: symbol);
      }
    });
  });

  group('lookup', () {
    test('is case-sensitive, because Co and CO are different things', () {
      expect(elementBySymbol('Co').atomicNumber, 27);
      expect(tryElementBySymbol('CO'), isNull);
      expect(tryElementBySymbol('co'), isNull);
    });

    test('names the unknown symbol in the error', () {
      expect(
          () => elementBySymbol('Xx'),
          throwsA(isA<UnknownElementError>()
              .having((e) => e.message, 'message', contains('Xx'))));
    });

    test('tryElementBySymbol returns null instead of throwing', () {
      expect(tryElementBySymbol('Xx'), isNull);
      expect(tryElementBySymbol('Fe')!.atomicNumber, 26);
    });
  });
}
