import 'dart:convert';

import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../core/formula_doc.dart';
import 'database.dart';

Map<String, Object?> inputValueToJson(InputValue v) => {
  'value': v.value,
  'uncertainty': v.uncertainty,
  'unit': v.unit,
};

InputValue inputValueFromJson(Map<String, Object?> json) => InputValue(
  (json['value']! as num).toDouble(),
  uncertainty: ((json['uncertainty'] as num?) ?? 0).toDouble(),
  unit: json['unit'] as String?,
);

@immutable
class HistoryRecord {
  const HistoryRecord({
    required this.id,
    required this.formulaId,
    required this.formulaName,
    required this.snapshot,
    required this.unknown,
    required this.inputs,
    required this.value,
    required this.uncertainty,
    required this.unit,
    required this.method,
    required this.createdAt,
  });

  final int id;
  final String? formulaId;
  final String formulaName;

  /// The formula exactly as it was run.
  final FormulaDoc snapshot;
  final String unknown;
  final Map<String, InputValue> inputs;

  /// Result in [unit], as displayed when it was computed.
  final double value;
  final double uncertainty;
  final String unit;
  final SolveMethod method;
  final DateTime createdAt;
}

class HistoryRepository {
  HistoryRepository(this._db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;

  Future<int> record({
    required FormulaDoc formula,
    required String unknown,
    required Map<String, InputValue> inputs,
    required SolveResult result,
  }) => _db
      .into(_db.historyEntries)
      .insert(
        HistoryEntriesCompanion.insert(
          formulaId: Value(formula.id),
          formulaName: formula.name,
          snapshot: formula.encode(),
          unknown: unknown,
          inputs: jsonEncode({
            for (final e in inputs.entries) e.key: inputValueToJson(e.value),
          }),
          resultValue: result.value,
          resultUncertainty: result.uncertainty,
          resultUnit: result.unit.symbol,
          method: result.method.name,
          createdAt: _clock(),
        ),
      );

  /// The record, or null when the row cannot be read (damaged, or written
  /// by a newer app). Unreadable rows are skipped so one bad row never
  /// hides the rest of the history.
  HistoryRecord? _tryRecord(HistoryRow row) {
    try {
      return _toRecord(row);
    } on Object catch (e) {
      debugPrint('Skipping unreadable history row ${row.id}: $e');
      return null;
    }
  }

  HistoryRecord _toRecord(HistoryRow row) {
    final raw = jsonDecode(row.inputs) as Map<String, Object?>;
    return HistoryRecord(
      id: row.id,
      formulaId: row.formulaId,
      formulaName: row.formulaName,
      snapshot: FormulaDoc.decode(row.snapshot),
      unknown: row.unknown,
      inputs: {
        for (final e in raw.entries)
          e.key: inputValueFromJson(e.value! as Map<String, Object?>),
      },
      value: row.resultValue,
      uncertainty: row.resultUncertainty,
      unit: row.resultUnit,
      method: SolveMethod.values.byName(row.method),
      createdAt: row.createdAt.toUtc(),
    );
  }

  Stream<List<HistoryRecord>> watchRecent({int limit = 200}) {
    final query = _db.select(_db.historyEntries)
      ..orderBy([
        (t) => OrderingTerm.desc(t.createdAt),
        (t) => OrderingTerm.desc(t.id),
      ])
      ..limit(limit);
    return query.watch().map(
      (rows) => [for (final row in rows) ?_tryRecord(row)],
    );
  }

  Future<HistoryRecord?> byId(int id) async {
    final row = await (_db.select(
      _db.historyEntries,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _tryRecord(row);
  }

  Future<void> delete(int id) =>
      (_db.delete(_db.historyEntries)..where((t) => t.id.equals(id))).go();

  Future<void> clear() => _db.delete(_db.historyEntries).go();
}
