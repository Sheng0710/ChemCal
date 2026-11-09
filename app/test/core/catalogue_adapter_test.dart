import 'package:chemcal/core/catalogue_adapter.dart';
import 'package:chemcal_catalogue/chemcal_catalogue.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/test_services.dart';

void main() {
  final colebrook = catalogueEntryById('fluids.colebrook')!;

  test('a catalogue entry becomes a workspace document with provenance', () {
    final doc = formulaDocFromCatalogue(colebrook);
    expect(doc.name, colebrook.name);
    expect(doc.expression, colebrook.expression);
    expect(doc.catalogueId, 'fluids.colebrook');
    expect(doc.catalogueVersion, colebrook.version);
    expect(doc.variables.firstWhere((v) => v.symbol == 'f').defaultValue, 0.02);
    expect(() => doc.toEngine(), returnsNormally);
  });

  test('each copy gets its own id', () {
    expect(
      formulaDocFromCatalogue(colebrook).id,
      isNot(formulaDocFromCatalogue(colebrook).id),
    );
  });

  test('every catalogue entry converts to a valid document', () {
    for (final e in allCatalogueEntries) {
      expect(
        () => formulaDocFromCatalogue(e).toEngine(),
        returnsNormally,
        reason: e.id,
      );
    }
  });

  test('the workspace reports which entries it already holds', () async {
    final services = memoryServices();
    expect(await services.formulas.watchCatalogueIds().first, isEmpty);
    final doc = formulaDocFromCatalogue(colebrook);
    await services.formulas.save(doc);
    expect(await services.formulas.watchCatalogueIds().first, {
      'fluids.colebrook',
    });
    // An edited copy keeps its provenance.
    await services.formulas.save(doc.copyWith(name: 'My Colebrook'));
    expect(await services.formulas.watchCatalogueIds().first, {
      'fluids.colebrook',
    });
    await services.database.close();
  });
}
