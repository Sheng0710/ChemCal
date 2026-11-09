import 'package:chemcal_catalogue/chemcal_catalogue.dart';

import 'formula_doc.dart';

/// Copies a catalogue entry into a new workspace document. The copy is the
/// user's to edit; [FormulaDoc.catalogueId] and [FormulaDoc.catalogueVersion]
/// keep the link to the original.
FormulaDoc formulaDocFromCatalogue(CatalogueEntry entry) => FormulaDoc(
      id: newId(),
      name: entry.name,
      category: entry.category,
      description: entry.description,
      expression: entry.expression,
      variables: [
        for (final v in entry.variables)
          VariableDoc(
            symbol: v.symbol,
            name: v.name,
            unit: v.unit,
            defaultValue: v.defaultValue,
          ),
      ],
      catalogueId: entry.id,
      catalogueVersion: entry.version,
    );
