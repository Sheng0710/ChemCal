/// Built-in formula packs for ChemCal.
library;

import 'src/catalogue_entry.dart';
import 'src/packs.g.dart';

export 'src/catalogue_entry.dart';
export 'src/packs.g.dart';

/// Every entry across all packs, in pack order.
List<CatalogueEntry> get allCatalogueEntries =>
    [for (final pack in cataloguePacks) ...pack.entries];

CatalogueEntry? catalogueEntryById(String id) {
  for (final entry in allCatalogueEntries) {
    if (entry.id == id) return entry;
  }
  return null;
}
