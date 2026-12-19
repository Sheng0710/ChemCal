import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../core/formula_doc.dart';
import 'database.dart';

/// One workspace row. A row whose stored document cannot be read (made by
/// a newer app, or damaged) is still listed, with [problem] saying why, so
/// one bad row never hides the others and the user can delete it.
@immutable
class FormulaEntry {
  const FormulaEntry({
    required this.id,
    required this.name,
    required this.document,
    required this.favourite,
    required this.createdAt,
    required this.updatedAt,
    this.problem,
  });

  final String id;
  final String name;

  /// The stored document, or null when it could not be read.
  final FormulaDoc? document;
  final bool favourite;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Why the stored document could not be read; null when it could.
  final String? problem;

  bool get isBroken => document == null;

  /// The document. Check [isBroken] first.
  FormulaDoc get doc =>
      document ?? (throw StateError(problem ?? 'unreadable formula'));
}

class FormulaRepository {
  FormulaRepository(this._db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;

  FormulaEntry _toEntry(FormulaRow row) {
    FormulaDoc? doc;
    String? problem;
    try {
      doc = FormulaDoc.decode(row.payload);
    } on FormatException catch (e) {
      problem = e.message;
    } on Object {
      // Anything else (absurd nesting overflowing the decoder) is still
      // just one unreadable row, never a reason to lose the whole list.
      problem = 'the stored formula is damaged';
    }
    return FormulaEntry(
      id: row.id,
      name: row.name,
      document: doc,
      problem: problem,
      favourite: row.favourite,
      createdAt: row.createdAt.toUtc(),
      updatedAt: row.updatedAt.toUtc(),
    );
  }

  /// Favourites first, then by name ignoring case. [query] matches name,
  /// category or expression, ignoring case. The workspace is small, so
  /// filtering happens in Dart where it can see the expression text.
  Stream<List<FormulaEntry>> watchAll({String query = ''}) {
    final needle = query.trim().toLowerCase();
    return _db.select(_db.formulas).watch().map((rows) {
      final entries =
          rows.map(_toEntry).where((e) {
            if (needle.isEmpty) return true;
            if (e.name.toLowerCase().contains(needle)) return true;
            if (e.isBroken) return false;
            return e.doc.category.toLowerCase().contains(needle) ||
                e.doc.expression.toLowerCase().contains(needle);
          }).toList()..sort((a, b) {
            if (a.favourite != b.favourite) return a.favourite ? -1 : 1;
            return a.name.toLowerCase().compareTo(b.name.toLowerCase());
          });
      return entries;
    });
  }

  /// Ids of catalogue entries already in the workspace, so the catalogue can
  /// show "In my formulas" rather than offering a silent duplicate.
  Stream<Set<String>> watchCatalogueIds() => watchAll().map(
    (entries) => {
      for (final e in entries)
        if (!e.isBroken && e.doc.catalogueId != null) e.doc.catalogueId!,
    },
  );

  Future<FormulaEntry?> byId(String id) async {
    final row = await (_db.select(
      _db.formulas,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _toEntry(row);
  }

  /// Validates [doc] with the engine before writing, so the workspace can
  /// never hold a formula that would fail when opened.
  Future<void> save(FormulaDoc doc) async {
    doc.toEngine();
    final now = _clock();
    final existing = await byId(doc.id);
    await _db
        .into(_db.formulas)
        .insertOnConflictUpdate(
          FormulasCompanion.insert(
            id: doc.id,
            name: doc.name,
            category: Value(doc.category),
            payload: doc.encode(),
            favourite: Value(existing?.favourite ?? false),
            createdAt: existing?.createdAt ?? now,
            updatedAt: now,
          ),
        );
  }

  Future<void> delete(String id) =>
      (_db.delete(_db.formulas)..where((t) => t.id.equals(id))).go();

  Future<void> setFavourite(String id, bool favourite) =>
      (_db.update(_db.formulas)..where((t) => t.id.equals(id))).write(
        FormulasCompanion(favourite: Value(favourite)),
      );
}
