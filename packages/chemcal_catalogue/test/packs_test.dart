import 'package:chemcal_catalogue/chemcal_catalogue.dart';
import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

void main() {
  test('four packs, every pack non-empty', () {
    expect(cataloguePacks.map((p) => p.key),
        ['stoichiometry', 'fluids', 'heat', 'reactors']);
    for (final pack in cataloguePacks) {
      expect(pack.entries, isNotEmpty, reason: pack.key);
    }
    expect(allCatalogueEntries, hasLength(58));
  });

  test('ids are unique and namespaced by pack', () {
    final ids = allCatalogueEntries.map((e) => e.id).toList();
    expect(ids.toSet().length, ids.length);
    for (final e in allCatalogueEntries) {
      expect(e.id, contains('.'), reason: e.id);
    }
  });

  test('every entry has a citation and validity limits', () {
    for (final e in allCatalogueEntries) {
      expect(e.citation.trim(), isNotEmpty, reason: e.id);
      expect(e.validity.trim(), isNotEmpty, reason: e.id);
    }
  });

  test('every entry parses and validates in the engine', () {
    for (final e in allCatalogueEntries) {
      expect(() => e.toFormula(), returnsNormally, reason: e.id);
    }
  });

  group('every worked example matches its independent reference', () {
    for (final e in allCatalogueEntries) {
      test(e.id, () {
        final r = e.solveExample();
        final tolerance = e.example.relativeTolerance * e.example.expected.abs() + 1e-300;
        expect(r.value, closeTo(e.example.expected, tolerance),
            reason: '${e.id}: engine ${r.value} vs reference ${e.example.expected}');
      });
    }
  });

  test('an unknown that needs a numeric solve has a default to start from', () {
    for (final e in allCatalogueEntries) {
      final formula = e.toFormula();
      if (isolate(formula.equation, e.example.unknown) != null) continue;
      expect(formula.variable(e.example.unknown).defaultValue, isNotNull,
          reason: '${e.id} solves ${e.example.unknown} numerically');
    }
  });

  test('lookup by id', () {
    expect(catalogueEntryById('fluids.reynolds')!.name, 'Reynolds number');
    expect(catalogueEntryById('nope'), isNull);
  });
}
