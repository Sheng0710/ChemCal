import '../../core/formula_doc.dart';
import '../../data/formula_repository.dart';

enum ClashChoice { keepBoth, replace, rename }

/// Adds a received formula to the workspace. Always under a new id, unless
/// the user explicitly chose to replace their own formula of the same name.
class ImportService {
  ImportService(this.formulas);
  final FormulaRepository formulas;

  Future<FormulaEntry?> clashFor(FormulaDoc doc) async {
    final name = doc.name.trim().toLowerCase();
    for (final e in await formulas.watchAll().first) {
      if (!e.isBroken && e.doc.name.trim().toLowerCase() == name) return e;
    }
    return null;
  }

  Future<FormulaDoc> add(
    FormulaDoc incoming, {
    ClashChoice choice = ClashChoice.keepBoth,
    String? newName,
  }) async {
    final existing = await clashFor(incoming);
    late final FormulaDoc toSave;
    if (existing == null) {
      toSave = incoming.copyWith(id: newId());
    } else {
      switch (choice) {
        case ClashChoice.replace:
          toSave = incoming.copyWith(id: existing.doc.id);
        case ClashChoice.rename:
          final name = newName?.trim() ?? '';
          if (name.isEmpty) throw ArgumentError('a new name is required');
          toSave = incoming.copyWith(id: newId(), name: name);
        case ClashChoice.keepBoth:
          toSave = incoming.copyWith(
            id: newId(),
            name: await _numbered(incoming.name),
          );
      }
    }
    await formulas.save(toSave);
    return toSave;
  }

  Future<String> _numbered(String name) async {
    final taken = {
      for (final e in await formulas.watchAll().first)
        if (!e.isBroken) e.doc.name.trim().toLowerCase(),
    };
    for (var n = 2; ; n++) {
      final candidate = '${name.trim()} ($n)';
      if (!taken.contains(candidate.toLowerCase())) return candidate;
    }
  }
}
