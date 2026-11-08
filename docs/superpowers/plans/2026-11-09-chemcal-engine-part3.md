# ChemCal Engine Implementation Plan — Part 3 (Chemistry)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans. Continues Parts 1 and 2; read Part 1's Global Constraints and Review Focus first.

**Spec:** `docs/superpowers/specs/2026-11-09-chemcal-design.md`

Covers Tasks 8–10: the element table, the chemical formula parser, and
molar mass with correct per-element aggregation.

---

## Task 8: Element table

**Files:**
- Create: `packages/chemcal_engine/lib/src/element.dart`
- Create: `packages/chemcal_engine/lib/src/element_table.dart`
- Modify: `packages/chemcal_engine/lib/chemcal_engine.dart`
- Test: `packages/chemcal_engine/test/element_table_test.dart`

**Interfaces:**
- Consumes: `UnknownElementError` (Task 1)
- Produces:
  - `class ChemicalElement` with `const ChemicalElement({required int atomicNumber, required String symbol, required String name, required double atomicWeight, required double atomicWeightUncertainty, required ElementWeightKind weightKind})`
  - `enum ElementWeightKind { measured, interval, longestLivedIsotope }`
  - `const List<ChemicalElement> periodicTable` — **all 118 elements**
  - `ChemicalElement elementBySymbol(String symbol)` — throws `UnknownElementError`
  - `ChemicalElement? tryElementBySymbol(String symbol)`
  - `ChemicalElement elementByAtomicNumber(int z)`

**Data source — transcribe exactly, do not estimate:**
IUPAC/CIAAW *Standard Atomic Weights 2021* (Prohaska et al., *Pure Appl.
Chem.* 2022, 94(5), 573–600). Record the source and the revision date in
a file-header comment.

Three weight kinds, because they are not the same kind of number and the
UI must be able to say so:

- `measured` — a single value with a published uncertainty in
  parentheses, e.g. `He 4.002602(2)` → weight `4.002602`, uncertainty
  `0.000002`.
- `interval` — published as a range because the isotopic composition
  varies in nature, e.g. `H [1.00784, 1.00811]`. Use the **conventional
  value** as the weight and **half the interval width** as the standard
  uncertainty: `H` → `1.008`, uncertainty `0.000135`. Twelve elements are
  of this kind: H, Li, B, C, N, O, Mg, Si, S, Cl, Br, Tl.
- `longestLivedIsotope` — no stable nuclide and no standard atomic
  weight, e.g. Tc, Pm, and everything from Po onward except Th, Pa and U.
  Use the mass number of the longest-lived isotope as the weight with
  uncertainty `0`, and mark the kind so the UI can flag that the value is
  conventional rather than measured.

- [ ] **Step 1: Write the failing test**

`packages/chemcal_engine/test/element_table_test.dart`:
```dart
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
  });

  test('symbols are unique', () {
    final symbols = periodicTable.map((e) => e.symbol).toSet();
    expect(symbols.length, 118);
  });

  test('atomic weight increases broadly with atomic number', () {
    // Not strictly monotonic (Te/I, Co/Ni, Ar/K, Th/Pa are inversions),
    // but the trend must hold across the table.
    expect(elementBySymbol('H').atomicWeight, lessThan(
      elementBySymbol('U').atomicWeight,
    ));
  });

  group('spot values against CIAAW 2021', () {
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
      'Ag': 107.8682,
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
    test('interval elements carry half the interval width', () {
      // H: [1.00784, 1.00811] -> u = (1.00811 - 1.00784) / 2 = 0.000135
      final h = elementBySymbol('H');
      expect(h.weightKind, ElementWeightKind.interval);
      expect(h.atomicWeightUncertainty, closeTo(0.000135, 1e-9));

      // O: [15.99903, 15.99977] -> u = 0.00037
      final o = elementBySymbol('O');
      expect(o.weightKind, ElementWeightKind.interval);
      expect(o.atomicWeightUncertainty, closeTo(0.00037, 1e-9));
    });

    test('exactly the twelve documented interval elements are marked', () {
      final interval = periodicTable
          .where((e) => e.weightKind == ElementWeightKind.interval)
          .map((e) => e.symbol)
          .toSet();
      expect(
        interval,
        {'H', 'Li', 'B', 'C', 'N', 'O', 'Mg', 'Si', 'S', 'Cl', 'Br', 'Tl'},
      );
    });

    test('measured elements carry their published uncertainty', () {
      // He 4.002602(2)
      final he = elementBySymbol('He');
      expect(he.weightKind, ElementWeightKind.measured);
      expect(he.atomicWeightUncertainty, closeTo(2e-6, 1e-12));

      // Fe 55.845(2)
      expect(
        elementBySymbol('Fe').atomicWeightUncertainty,
        closeTo(0.002, 1e-9),
      );
    });

    test('elements with no stable nuclide are flagged, not given a fake u', () {
      for (final symbol in ['Tc', 'Pm', 'Po', 'At', 'Rn', 'Fr', 'Ra', 'Np']) {
        final element = elementBySymbol(symbol);
        expect(
          element.weightKind,
          ElementWeightKind.longestLivedIsotope,
          reason: '$symbol should be flagged as conventional',
        );
        expect(element.atomicWeightUncertainty, 0.0, reason: symbol);
      }
    });

    test('thorium, protactinium and uranium DO have standard weights', () {
      for (final symbol in ['Th', 'Pa', 'U']) {
        expect(
          elementBySymbol(symbol).weightKind,
          ElementWeightKind.measured,
          reason: symbol,
        );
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
        throwsA(
          isA<UnknownElementError>()
              .having((e) => e.message, 'message', contains('Xx')),
        ),
      );
    });

    test('tryElementBySymbol returns null instead of throwing', () {
      expect(tryElementBySymbol('Xx'), isNull);
      expect(tryElementBySymbol('Fe')!.atomicNumber, 26);
    });
  });
}
```

- [ ] **Step 2: Run it to make sure it fails**

Run: `cd packages/chemcal_engine && dart test test/element_table_test.dart`
Expected: FAIL — `Undefined name 'periodicTable'`.

- [ ] **Step 3: Implement the element type**

`packages/chemcal_engine/lib/src/element.dart`:
```dart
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
  /// varies. The weight is the conventional value; the uncertainty is
  /// half the interval width.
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
```

- [ ] **Step 4: Transcribe the element table**

`packages/chemcal_engine/lib/src/element_table.dart`. Transcribe **all
118 elements** from the cited CIAAW 2021 table. Do not estimate or
interpolate any value; every number comes from the source. The file
header must carry the citation:

```dart
import 'element.dart';
import 'errors.dart';

/// Standard atomic weights from IUPAC/CIAAW 2021.
///
/// Source: Prohaska, T. et al. "Standard atomic weights of the elements
/// 2021 (IUPAC Technical Report)." Pure and Applied Chemistry 94(5),
/// 573-600, 2022. https://ciaaw.org/atomic-weights.htm
///
/// Transcribed 2026-11-09. Interval elements use the conventional value
/// with half the interval width as standard uncertainty; elements with no
/// stable nuclide use the longest-lived isotope mass number with zero
/// uncertainty and are marked accordingly.
const List<ChemicalElement> periodicTable = [
  ChemicalElement(
    atomicNumber: 1,
    symbol: 'H',
    name: 'Hydrogen',
    atomicWeight: 1.008,
    atomicWeightUncertainty: 0.000135, // [1.00784, 1.00811]
    weightKind: ElementWeightKind.interval,
  ),
  ChemicalElement(
    atomicNumber: 2,
    symbol: 'He',
    name: 'Helium',
    atomicWeight: 4.002602,
    atomicWeightUncertainty: 0.000002,
    weightKind: ElementWeightKind.measured,
  ),
  ChemicalElement(
    atomicNumber: 3,
    symbol: 'Li',
    name: 'Lithium',
    atomicWeight: 6.94,
    atomicWeightUncertainty: 0.0295, // [6.938, 6.997]
    weightKind: ElementWeightKind.interval,
  ),
  ChemicalElement(
    atomicNumber: 4,
    symbol: 'Be',
    name: 'Beryllium',
    atomicWeight: 9.0121831,
    atomicWeightUncertainty: 0.0000005,
    weightKind: ElementWeightKind.measured,
  ),
  ChemicalElement(
    atomicNumber: 5,
    symbol: 'B',
    name: 'Boron',
    atomicWeight: 10.81,
    atomicWeightUncertainty: 0.0075, // [10.806, 10.821]
    weightKind: ElementWeightKind.interval,
  ),
  ChemicalElement(
    atomicNumber: 6,
    symbol: 'C',
    name: 'Carbon',
    atomicWeight: 12.011,
    atomicWeightUncertainty: 0.001, // [12.0096, 12.0116]
    weightKind: ElementWeightKind.interval,
  ),
  ChemicalElement(
    atomicNumber: 7,
    symbol: 'N',
    name: 'Nitrogen',
    atomicWeight: 14.007,
    atomicWeightUncertainty: 0.000425, // [14.00643, 14.00728]
    weightKind: ElementWeightKind.interval,
  ),
  ChemicalElement(
    atomicNumber: 8,
    symbol: 'O',
    name: 'Oxygen',
    atomicWeight: 15.999,
    atomicWeightUncertainty: 0.00037, // [15.99903, 15.99977]
    weightKind: ElementWeightKind.interval,
  ),
  // ... continue for Z = 9 through 118, following exactly this pattern.
];
```

**The ellipsis above is a transcription instruction, not a placeholder:**
every remaining entry's content is fully determined by the cited table,
and `element_table_test.dart` fails until all 118 are present with the
documented kinds. Work through the source table in order.

Then the lookup functions, in the same file:

```dart
final Map<String, ChemicalElement> _bySymbol = {
  for (final element in periodicTable) element.symbol: element,
};

/// Looks up an element by its symbol, case-sensitively.
///
/// Case matters: `Co` is cobalt and `CO` is carbon monoxide. Accepting
/// either would make `CO` ambiguous in a chemical formula.
ChemicalElement elementBySymbol(String symbol) {
  final element = _bySymbol[symbol];
  if (element == null) {
    throw UnknownElementError('unknown element symbol "$symbol"');
  }
  return element;
}

ChemicalElement? tryElementBySymbol(String symbol) => _bySymbol[symbol];

ChemicalElement elementByAtomicNumber(int z) {
  if (z < 1 || z > periodicTable.length) {
    throw UnknownElementError('no element with atomic number $z');
  }
  return periodicTable[z - 1];
}
```

- [ ] **Step 5: Export them**

In `packages/chemcal_engine/lib/chemcal_engine.dart` add:
```dart
export 'src/element.dart';
export 'src/element_table.dart';
```

- [ ] **Step 6: Run the tests and make sure they pass**

Run: `cd packages/chemcal_engine && dart test test/element_table_test.dart`
Expected: all PASS. The completeness test is the gate — it fails until
every element is transcribed.

- [ ] **Step 7: Run the whole suite and the analyzer**

Run: `cd packages/chemcal_engine && dart test && dart analyze`
Expected: all PASS, `No issues found!`

- [ ] **Step 8: Commit**

```bash
git add -A
git commit -m "feat(engine): add IUPAC/CIAAW 2021 element table with uncertainties"
```

---

## Task 9: Chemical formula parser

**Files:**
- Create: `packages/chemcal_engine/lib/src/chemical_formula.dart`
- Modify: `packages/chemcal_engine/lib/chemcal_engine.dart`
- Test: `packages/chemcal_engine/test/chemical_formula_test.dart`

**Interfaces:**
- Consumes: `tryElementBySymbol` (Task 8), `FormulaSyntaxError`, `UnknownElementError`, `LimitExceededError` (Task 1)
- Produces:
  - `class ChemicalFormula` with `final String source`, `final Map<String, int> composition` (element symbol → total atom count, unmodifiable), `final int charge`
  - `factory ChemicalFormula.parse(String source)`
  - `int atomCount(String symbol)` → 0 when absent
  - `int get totalAtoms`
  - `String get normalised` — composition rendered in Hill order (C, then H, then the rest alphabetically)

**This task owns Review Focus item 3** (malformed or unknown formula).

Grammar, per spec §4.4:
```
Formula  := Hydrate (('·' | '*' | '.') Hydrate)*   then optional charge
Hydrate  := Count? Group+
Group    := (Element | '(' Formula ')' | '[' Formula ']') Count?
Element  := uppercase lowercase?
Count    := digits (1 or more, value >= 1)
Charge   := '^' digits? ('+' | '-')  |  ('+' | '-') digits?
```

- [ ] **Step 1: Write the failing test**

`packages/chemcal_engine/test/chemical_formula_test.dart`:
```dart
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
      final ammonium = ChemicalFormula.parse('NH4+');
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
      expect(() => ChemicalFormula.parse(''), throwsA(isA<FormulaSyntaxError>()));
      expect(() => ChemicalFormula.parse('   '), throwsA(isA<FormulaSyntaxError>()));
    });

    test('an empty group', () {
      expect(() => ChemicalFormula.parse('Ca()2'), throwsA(isA<FormulaSyntaxError>()));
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
```

- [ ] **Step 2: Run it to make sure it fails**

Run: `cd packages/chemcal_engine && dart test test/chemical_formula_test.dart`
Expected: FAIL — `Undefined name 'ChemicalFormula'`.

- [ ] **Step 3: Implement the parser**

`packages/chemcal_engine/lib/src/chemical_formula.dart`:
```dart
import 'dart:collection';

import 'package:meta/meta.dart';

import 'element_table.dart';
import 'errors.dart';

/// Maximum nesting depth and maximum subscript, so a malformed or hostile
/// formula cannot exhaust the stack or overflow a count.
const int _maxDepth = 16;
const int _maxCount = 1000000;

/// A parsed chemical species: its element composition and net charge.
///
/// Composition is accumulated per element across the whole formula, so
/// `CH3COOH` yields `{C: 2, H: 4, O: 2}`. Aggregating here rather than
/// later is what lets molar-mass uncertainty treat the four hydrogens as
/// one four-times contribution instead of four independent ones.
@immutable
class ChemicalFormula {
  ChemicalFormula._({
    required this.source,
    required Map<String, int> composition,
    required this.charge,
  }) : composition = UnmodifiableMapView(composition);

  factory ChemicalFormula.parse(String source) {
    final parser = _FormulaParser(source);
    return parser.parse();
  }

  /// The text the user typed, kept verbatim for display.
  final String source;

  /// Element symbol to total atom count.
  final Map<String, int> composition;

  /// Net charge; zero for a neutral species.
  final int charge;

  int atomCount(String symbol) => composition[symbol] ?? 0;

  int get totalAtoms =>
      composition.values.fold<int>(0, (sum, count) => sum + count);

  /// Composition in Hill order: carbon, then hydrogen, then the remaining
  /// elements alphabetically. This is the conventional way to write a
  /// formula so that two spellings of the same species compare equal.
  String get normalised {
    final symbols = composition.keys.toList()..sort();
    final ordered = <String>[
      if (composition.containsKey('C')) 'C',
      if (composition.containsKey('H')) 'H',
      ...symbols.where((s) => s != 'C' && s != 'H'),
    ];
    final buffer = StringBuffer();
    for (final symbol in ordered) {
      buffer.write(symbol);
      final count = composition[symbol]!;
      if (count != 1) buffer.write(count);
    }
    return buffer.toString();
  }

  @override
  String toString() => 'ChemicalFormula($source -> $normalised, charge $charge)';
}

class _FormulaParser {
  _FormulaParser(this._source);

  final String _source;
  int _pos = 0;
  int _depth = 0;

  bool get _atEnd => _pos >= _source.length;
  String _peek() => _source[_pos];

  ChemicalFormula parse() {
    final trimmed = _source.trim();
    if (trimmed.isEmpty) {
      throw const FormulaSyntaxError('the formula is empty');
    }

    final totals = <String, int>{};
    var charge = 0;

    // Hydrate segments, each optionally prefixed by a multiplier.
    while (true) {
      final segment = _parseHydrateSegment();
      segment.forEach((symbol, count) {
        totals[symbol] = (totals[symbol] ?? 0) + count;
      });
      _skipSpace();
      if (_atEnd) break;
      final c = _peek();
      if (c == '·' || c == '*' || c == '.') {
        _pos++;
        continue;
      }
      break;
    }

    charge = _parseTrailingCharge();

    _skipSpace();
    if (!_atEnd) {
      throw FormulaSyntaxError(
        'unexpected "${_peek()}" at position $_pos in "$_source"',
      );
    }
    if (totals.isEmpty) {
      throw const FormulaSyntaxError('the formula contains no elements');
    }

    return ChemicalFormula._(
      source: _source,
      composition: totals,
      charge: charge,
    );
  }

  /// A hydrate segment: an optional leading multiplier followed by groups.
  /// The leading multiplier is only legal after a separator, so a bare
  /// `2H2O` is rejected — accepting it would silently scale a molar mass.
  Map<String, int> _parseHydrateSegment() {
    _skipSpace();
    var multiplier = 1;
    final isFirstSegment = _pos == 0 ||
        _source.substring(0, _pos).trim().isEmpty;
    if (!_atEnd && _isDigit(_peek())) {
      if (isFirstSegment) {
        throw FormulaSyntaxError(
          'a formula cannot start with the number at position $_pos in '
          '"$_source"; a leading multiplier is only valid after a hydrate '
          'separator such as ·',
        );
      }
      multiplier = _readCount();
    }

    final groups = _parseGroupSequence();
    if (multiplier == 1) return groups;
    return {
      for (final entry in groups.entries)
        entry.key: _checkedMultiply(entry.value, multiplier),
    };
  }

  Map<String, int> _parseGroupSequence() {
    final totals = <String, int>{};
    var sawAny = false;
    while (!_atEnd) {
      final c = _peek();
      if (c == '(' || c == '[') {
        final closing = c == '(' ? ')' : ']';
        _pos++;
        _depth++;
        if (_depth > _maxDepth) {
          throw LimitExceededError(
            'the formula nests more than $_maxDepth levels deep',
          );
        }
        final inner = _parseGroupSequence();
        if (_atEnd || _peek() != closing) {
          throw FormulaSyntaxError(
            'missing "$closing" for the group opened before position $_pos '
            'in "$_source"',
          );
        }
        _pos++;
        _depth--;
        if (inner.isEmpty) {
          throw FormulaSyntaxError(
            'the group ending at position $_pos in "$_source" is empty',
          );
        }
        final count = _atEnd || !_isDigit(_peek()) ? 1 : _readCount();
        inner.forEach((symbol, n) {
          totals[symbol] =
              (totals[symbol] ?? 0) + _checkedMultiply(n, count);
        });
        sawAny = true;
        continue;
      }
      if (c == ')' || c == ']') break;
      if (c == '·' || c == '*' || c == '.') break;
      if (c == '^' || c == '+' || c == '-') break;
      if (_isUpper(c)) {
        final symbol = _readElementSymbol();
        final count = _atEnd || !_isDigit(_peek()) ? 1 : _readCount();
        totals[symbol] = (totals[symbol] ?? 0) + count;
        sawAny = true;
        continue;
      }
      throw FormulaSyntaxError(
        'unexpected "$c" at position $_pos in "$_source"',
      );
    }
    if (!sawAny) return <String, int>{};
    return totals;
  }

  String _readElementSymbol() {
    final start = _pos;
    _pos++; // the uppercase letter
    if (!_atEnd && _isLower(_peek())) {
      _pos++;
    }
    var symbol = _source.substring(start, _pos);
    if (tryElementBySymbol(symbol) != null) return symbol;

    // A two-letter guess may be wrong: in `CO`, `Co` is a real element but
    // the intended reading is C + O. Retry with one letter before failing.
    if (symbol.length == 2) {
      final single = symbol.substring(0, 1);
      if (tryElementBySymbol(single) != null) {
        _pos = start + 1;
        return single;
      }
    }
    throw UnknownElementError(
      'unknown element "$symbol" at position $start in "$_source"',
    );
  }

  int _readCount() {
    final start = _pos;
    while (!_atEnd && _isDigit(_peek())) {
      _pos++;
    }
    final text = _source.substring(start, _pos);
    final value = int.tryParse(text);
    if (value == null) {
      throw FormulaSyntaxError(
        'cannot read the number "$text" at position $start in "$_source"',
      );
    }
    if (value == 0) {
      throw FormulaSyntaxError(
        'a subscript cannot be zero, at position $start in "$_source"',
      );
    }
    if (value > _maxCount) {
      throw LimitExceededError(
        'the subscript $value at position $start exceeds the maximum '
        '$_maxCount',
      );
    }
    return value;
  }

  int _parseTrailingCharge() {
    _skipSpace();
    if (_atEnd) return 0;
    var magnitude = 1;
    if (_peek() == '^') {
      _pos++;
      if (!_atEnd && _isDigit(_peek())) {
        magnitude = _readCount();
      }
      if (_atEnd || (_peek() != '+' && _peek() != '-')) {
        throw FormulaSyntaxError(
          'a charge must end in + or -, at position $_pos in "$_source"',
        );
      }
      final sign = _peek() == '-' ? -1 : 1;
      _pos++;
      return sign * magnitude;
    }
    if (_peek() == '+' || _peek() == '-') {
      final sign = _peek() == '-' ? -1 : 1;
      _pos++;
      if (!_atEnd && _isDigit(_peek())) {
        magnitude = _readCount();
      }
      return sign * magnitude;
    }
    return 0;
  }

  int _checkedMultiply(int a, int b) {
    final product = a * b;
    if (product > _maxCount) {
      throw LimitExceededError(
        'the atom count $product in "$_source" exceeds the maximum $_maxCount',
      );
    }
    return product;
  }

  void _skipSpace() {
    while (!_atEnd && _source[_pos] == ' ') {
      _pos++;
    }
  }

  static bool _isDigit(String c) {
    final code = c.codeUnitAt(0);
    return code >= 0x30 && code <= 0x39;
  }

  static bool _isUpper(String c) {
    final code = c.codeUnitAt(0);
    return code >= 0x41 && code <= 0x5A;
  }

  static bool _isLower(String c) {
    final code = c.codeUnitAt(0);
    return code >= 0x61 && code <= 0x7A;
  }
}
```

- [ ] **Step 4: Export it**

In `packages/chemcal_engine/lib/chemcal_engine.dart` add:
```dart
export 'src/chemical_formula.dart';
```

- [ ] **Step 5: Run the tests and make sure they pass**

Run: `cd packages/chemcal_engine && dart test test/chemical_formula_test.dart`
Expected: all PASS.

Two tests are likely to need attention on first run, and both are worth
understanding rather than working around:

- *runaway nesting* — the depth guard must fire before Dart's own stack
  overflow, which is why `_maxDepth` is 16 and not 1000.
- *`H2O)`* — the trailing `)` is not consumed by `_parseGroupSequence`
  (it breaks on a closing bracket), so the "unexpected character" check at
  the end of `parse()` is what reports it. The error message must contain
  the position, which the test asserts.

- [ ] **Step 6: Run the whole suite and the analyzer**

Run: `cd packages/chemcal_engine && dart test && dart analyze`
Expected: all PASS, `No issues found!`

- [ ] **Step 7: Commit**

```bash
git add -A
git commit -m "feat(engine): add chemical formula parser with groups, hydrates and charge"
```

---

## Task 10: Molar mass

**Files:**
- Create: `packages/chemcal_engine/lib/src/molar_mass.dart`
- Modify: `packages/chemcal_engine/lib/chemcal_engine.dart`
- Test: `packages/chemcal_engine/test/molar_mass_test.dart`

**Interfaces:**
- Consumes: `ChemicalFormula` (Task 9), `elementBySymbol` (Task 8), `Quantity`, `Dimension`, `Gradient`
- Produces:
  - `Quantity molarMass(ChemicalFormula formula)` — in SI base units, kg/mol
  - `double molarMassGramsPerMole(ChemicalFormula formula)` — convenience, g/mol
  - `Map<String, double> massFractions(ChemicalFormula formula)` — element symbol → mass fraction, summing to 1
  - `const Dimension molarMassDimension = Dimension(mass: 2, amount: -2)`
  - Element gradient ids are derived from atomic number as `elementGradientId(int atomicNumber)` → `-atomicNumber`, kept **negative** so they can never collide with the positive ids the evaluator assigns to user variables

- [ ] **Step 1: Write the failing test**

`packages/chemcal_engine/test/molar_mass_test.dart`:
```dart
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
      // H2O: u = sqrt((2*u_H)^2 + u_O^2)
      //        = sqrt((2*0.000135)^2 + 0.00037^2) = 4.58e-4 g/mol
      // Treating the two hydrogens as independent would give
      // sqrt(2*u_H^2 + u_O^2) = 4.0e-4, which understates it.
      final expected = math.sqrt(
        math.pow(2 * 0.000135, 2) + math.pow(0.00037, 2),
      );
      final m = molarMass(ChemicalFormula.parse('H2O'));
      // convert kg/mol back to g/mol for comparison
      expect(m.standardUncertainty * 1000, closeTo(expected, 1e-9));
    });

    test('the understated independent-atoms value is NOT what we produce', () {
      final wrong = math.sqrt(
        2 * math.pow(0.000135, 2) + math.pow(0.00037, 2),
      );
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
```

- [ ] **Step 2: Run it to make sure it fails**

Run: `cd packages/chemcal_engine && dart test test/molar_mass_test.dart`
Expected: FAIL — `Undefined name 'molarMass'`.

- [ ] **Step 3: Implement molar mass**

`packages/chemcal_engine/lib/src/molar_mass.dart`:
```dart
import 'chemical_formula.dart';
import 'dimension.dart';
import 'element.dart';
import 'element_table.dart';
import 'gradient.dart';
import 'quantity.dart';

/// Dimension of molar mass: mass per amount of substance.
const Dimension molarMassDimension = Dimension(mass: 2, amount: -2);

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

  final gramsPerMole = sum + compensation;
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
      entry.key: elementBySymbol(entry.key).atomicWeight *
          entry.value *
          1e-3 /
          total,
  };
}
```

- [ ] **Step 4: Export it**

In `packages/chemcal_engine/lib/chemcal_engine.dart` add:
```dart
export 'src/molar_mass.dart';
```

- [ ] **Step 5: Run the tests and make sure they pass**

Run: `cd packages/chemcal_engine && dart test test/molar_mass_test.dart`
Expected: all PASS.

If a golden molar mass is off in the third decimal, check the element
table against CIAAW 2021 before changing the expected value — the 2021
weights differ from older textbook tables, and the table is the thing to
trust.

- [ ] **Step 6: Run the whole suite and the analyzer**

Run: `cd packages/chemcal_engine && dart test && dart analyze`
Expected: all PASS, `No issues found!`

- [ ] **Step 7: Commit**

```bash
git add -A
git commit -m "feat(engine): add molar mass with per-element uncertainty aggregation"
```

---

## Tasks 11 to 16

Continued in `2026-11-09-chemcal-engine-part4.md`: the expression lexer
and Pratt parser, the evaluator with constants and chemistry functions,
the `Formula` model with symbolic isolation, the Brent solver with
implicit-function-theorem uncertainty, Monte Carlo verification of
propagated uncertainty, and the public API with end-to-end tests.
