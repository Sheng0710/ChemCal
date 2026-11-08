import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

void main() {
  Map<String, int> compositionOf(String s) =>
      ChemicalFormula.parse(s).composition;

  group('simple formulas', () {
    test('a single element', () {
      expect(compositionOf('Fe'), {'Fe': 1});
    });

    test('an element with a count', () {
      expect(compositionOf('O2'), {'O': 2});
    });

    test('several elements', () {
      expect(compositionOf('H2O'), {'H': 2, 'O': 1});
      expect(compositionOf('H2SO4'), {'H': 2, 'S': 1, 'O': 4});
      expect(compositionOf('NaCl'), {'Na': 1, 'Cl': 1});
    });

    test('two-letter symbols are not split into two elements', () {
      // Co is cobalt, not carbon + oxygen.
      expect(compositionOf('Co'), {'Co': 1});
      expect(compositionOf('CO'), {'C': 1, 'O': 1});
    });

    test('a repeated element accumulates rather than overwriting', () {
      // CH3COOH has 4 H and 2 O written in two places each.
      expect(compositionOf('CH3COOH'), {'C': 2, 'H': 4, 'O': 2});
    });
  });

  group('groups', () {
    test('parenthesised group with a multiplier', () {
      expect(compositionOf('Ca(OH)2'), {'Ca': 1, 'O': 2, 'H': 2});
    });

    test('nested groups multiply through', () {
      expect(
        compositionOf('Al2(SO4)3'),
        {'Al': 2, 'S': 3, 'O': 12},
      );
      expect(
        compositionOf('K4[Fe(CN)6]'),
        {'K': 4, 'Fe': 1, 'C': 6, 'N': 6},
      );
    });

    test('a group without a multiplier counts once', () {
      expect(compositionOf('(NH4)Cl'), {'N': 1, 'H': 4, 'Cl': 1});
    });

    test('deeply nested groups are handled', () {
      expect(
        compositionOf('Ca3(PO4)2'),
        {'Ca': 3, 'P': 2, 'O': 8},
      );
    });
  });

  group('hydrates', () {
    test('the middle dot separates a hydrate', () {
      expect(
        compositionOf('CuSO4·5H2O'),
        {'Cu': 1, 'S': 1, 'O': 9, 'H': 10},
      );
    });

    test('an asterisk or full stop works as the separator too', () {
      expect(compositionOf('CuSO4*5H2O'), compositionOf('CuSO4·5H2O'));
      expect(compositionOf('CuSO4.5H2O'), compositionOf('CuSO4·5H2O'));
    });

    test('a hydrate with no leading count', () {
      expect(compositionOf('NaCl·H2O'), {'Na': 1, 'Cl': 1, 'H': 2, 'O': 1});
    });

    test('multiple hydrate segments', () {
      expect(
        compositionOf('KAl(SO4)2·12H2O'),
        {'K': 1, 'Al': 1, 'S': 2, 'O': 20, 'H': 24},
      );
    });
  });

  group('charge', () {
    test('a caret charge is read and stripped from the composition', () {
      final sulfate = ChemicalFormula.parse('SO4^2-');
      expect(sulfate.composition, {'S': 1, 'O': 4});
      expect(sulfate.charge, -2);
    });

    test('a trailing sign without a digit means one', () {
      expect(ChemicalFormula.parse('OH-').charge, -1);
      expect(ChemicalFormula.parse('Na+').charge, 1);
    });

    test('a positive polyatomic charge', () {
      final ammonium = ChemicalFormula.parse('NH4^+');
      expect(ammonium.composition, {'N': 1, 'H': 4});
      expect(ammonium.charge, 1);
    });

    test('an uncharged formula has charge zero', () {
      expect(ChemicalFormula.parse('H2O').charge, 0);
    });
  });

  group('malformed input is rejected by name and position', () {
    test('an unknown element symbol', () {
      expect(
        () => ChemicalFormula.parse('Xx2O'),
        throwsA(
          isA<UnknownElementError>()
              .having((e) => e.message, 'message', contains('Xx')),
        ),
      );
    });

    test('an unknown two-letter symbol is named whole', () {
      // `Hx` must be reported as an unknown element, not as hydrogen
      // followed by a stray "x".
      expect(
        () => ChemicalFormula.parse('Hx2O'),
        throwsA(isA<UnknownElementError>()
            .having((e) => e.message, 'message', contains('"Hx"'))),
      );
    });

    test('an unmatched closing bracket', () {
      expect(
        () => ChemicalFormula.parse('H2O)'),
        throwsA(
          isA<FormulaSyntaxError>()
              .having((e) => e.message, 'message', contains('3')),
        ),
      );
    });

    test('an unmatched opening bracket', () {
      expect(
        () => ChemicalFormula.parse('Ca(OH2'),
        throwsA(isA<FormulaSyntaxError>()),
      );
    });

    test('mismatched bracket kinds', () {
      expect(
        () => ChemicalFormula.parse('K4[Fe(CN)6)'),
        throwsA(isA<FormulaSyntaxError>()),
      );
    });

    test('an empty formula', () {
      expect(
          () => ChemicalFormula.parse(''), throwsA(isA<FormulaSyntaxError>()));
      expect(() => ChemicalFormula.parse('   '),
          throwsA(isA<FormulaSyntaxError>()));
    });

    test('an empty group', () {
      expect(() => ChemicalFormula.parse('Ca()2'),
          throwsA(isA<FormulaSyntaxError>()));
    });

    test('a zero subscript', () {
      expect(
        () => ChemicalFormula.parse('C0'),
        throwsA(
          isA<FormulaSyntaxError>()
              .having((e) => e.message, 'message', contains('zero')),
        ),
      );
    });

    test('a lowercase start is not a valid symbol', () {
      expect(
        () => ChemicalFormula.parse('h2o'),
        throwsA(isA<FormulaSyntaxError>()),
      );
    });

    test('a leading count outside a hydrate is rejected', () {
      // 2H2O is only meaningful as a hydrate segment, not a standalone
      // species; accepting it would silently halve or double molar masses.
      expect(
        () => ChemicalFormula.parse('2H2O'),
        throwsA(isA<FormulaSyntaxError>()),
      );
    });

    test('a stray operator', () {
      expect(() => ChemicalFormula.parse('H2-O'), throwsA(isA<ChemCalError>()));
    });

    test('an absurd subscript is capped rather than overflowing', () {
      expect(
        () => ChemicalFormula.parse('C100000000'),
        throwsA(isA<LimitExceededError>()),
      );
    });

    test('runaway nesting is capped', () {
      final deep = '${'(' * 100}H${')' * 100}';
      expect(
        () => ChemicalFormula.parse(deep),
        throwsA(isA<LimitExceededError>()),
      );
    });
  });

  group('helpers', () {
    test('atomCount reports zero for an absent element', () {
      final water = ChemicalFormula.parse('H2O');
      expect(water.atomCount('H'), 2);
      expect(water.atomCount('Fe'), 0);
    });

    test('totalAtoms sums the composition', () {
      expect(ChemicalFormula.parse('C6H12O6').totalAtoms, 24);
    });

    test('normalised renders in Hill order', () {
      expect(ChemicalFormula.parse('H2SO4').normalised, 'H2O4S');
      expect(ChemicalFormula.parse('CH3COOH').normalised, 'C2H4O2');
      expect(ChemicalFormula.parse('NaCl').normalised, 'ClNa');
    });

    test('composition is not mutable from outside', () {
      final water = ChemicalFormula.parse('H2O');
      expect(() => water.composition['Fe'] = 1, throwsUnsupportedError);
    });

    test('source is preserved verbatim for display', () {
      expect(ChemicalFormula.parse('CuSO4·5H2O').source, 'CuSO4·5H2O');
    });
  });
}
