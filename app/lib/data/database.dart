import 'package:drift/drift.dart';
import 'package:drift/native.dart';

part 'database.g.dart';

/// The user's workspace: custom formulas and ones added from the
/// catalogue. The full [FormulaDoc] lives in [payload] as JSON; the other
/// columns exist for ordering and search.
@DataClassName('FormulaRow')
class Formulas extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get category => text().withDefault(const Constant(''))();
  TextColumn get payload => text()();
  BoolColumn get favourite => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// One saved calculation. [snapshot] is the formula exactly as it was run,
/// so later edits or deletion of the formula never change what this record
/// claims to have computed.
@DataClassName('HistoryRow')
class HistoryEntries extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get formulaId => text().nullable()();
  TextColumn get formulaName => text()();
  TextColumn get snapshot => text()();
  TextColumn get unknown => text()();
  TextColumn get inputs => text()();
  RealColumn get resultValue => real()();
  RealColumn get resultUncertainty => real()();
  TextColumn get resultUnit => text()();
  TextColumn get method => text()();
  DateTimeColumn get createdAt => dateTime()();
}

@DataClassName('SettingRow')
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

@DriftDatabase(tables: [Formulas, HistoryEntries, Settings])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// An in-memory database for tests.
  ///
  /// Streams close synchronously so that widget tests, which run on a fake
  /// clock, can close the database without waiting on timers that clock
  /// never fires.
  AppDatabase.memory()
    : super(
        DatabaseConnection(
          NativeDatabase.memory(),
          closeStreamsSynchronously: true,
        ),
      );

  @override
  int get schemaVersion => 1;
}
