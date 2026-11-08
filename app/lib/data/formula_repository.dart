import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../core/formula_doc.dart';
import 'database.dart';

@immutable
class FormulaEntry {
  const FormulaEntry({
    required this.doc,
    required this.favourite,
    required this.createdAt,
    required this.updatedAt,
  });

  final FormulaDoc doc;
  final bool favourite;
  final DateTime createdAt;
  final DateTime updatedAt;
}

class FormulaRepository {
  FormulaRepository(this._db, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;

  FormulaEntry _toEntry(FormulaRow row) => FormulaEntry(
        doc: FormulaDoc.decode(row.payload),
        favourite: row.favourite,
        createdAt: row.createdAt.toUtc(),
        updatedAt: row.updatedAt.toUtc(),
      );

  /// Favourites first, then by name ignoring case. [query] matches name,
  /// category or expression, ignoring case. The workspace is small, so
  /// filtering happens in Dart where it can see the expression text.
  Stream<List<FormulaEntry>> watchAll({String query = ''}) {
    final needle = query.trim().toLowerCase();
    return _db.select(_db.formulas).watch().map((rows) {
      final entries = rows.map(_toEntry).where((e) {
        if (needle.isEmpty) return true;
        return e.doc.name.toLowerCase().contains(needle) ||
            e.doc.category.toLowerCase().contains(needle) ||
            e.doc.expression.toLowerCase().contains(needle);
      }).toList()
        ..sort((a, b) {
          if (a.favourite != b.favourite) return a.favourite ? -1 : 1;
          return a.doc.name.toLowerCase().compareTo(b.doc.name.toLowerCase());
        });
      return entries;
    });
  }

  Future<FormulaEntry?> byId(String id) async {
    final row = await (_db.select(_db.formulas)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    return row == null ? null : _toEntry(row);
  }

  /// Validates [doc] with the engine before writing, so the workspace can
  /// never hold a formula that would fail when opened.
  Future<void> save(FormulaDoc doc) async {
    doc.toEngine();
    final now = _clock();
    final existing = await byId(doc.id);
    await _db.into(_db.formulas).insertOnConflictUpdate(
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
      (_db.update(_db.formulas)..where((t) => t.id.equals(id)))
          .write(FormulasCompanion(favourite: Value(favourite)));
}
