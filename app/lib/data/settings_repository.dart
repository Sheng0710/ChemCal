import 'database.dart';

enum ThemeChoice { dark, light, system }

class SettingsRepository {
  SettingsRepository(this._db);

  final AppDatabase _db;

  static const _sigFigsKey = 'sigFigs';
  static const _themeKey = 'theme';

  Stream<String?> _watch(String key) =>
      (_db.select(_db.settings)..where((t) => t.key.equals(key)))
          .watchSingleOrNull()
          .map((row) => row?.value);

  Future<void> _set(String key, String value) =>
      _db.into(_db.settings).insertOnConflictUpdate(
            SettingsCompanion.insert(key: key, value: value),
          );

  Stream<int> watchSigFigs() =>
      _watch(_sigFigsKey).map((v) => int.tryParse(v ?? '') ?? 6);

  Future<void> setSigFigs(int value) =>
      _set(_sigFigsKey, value.clamp(2, 12).toString());

  Stream<ThemeChoice> watchTheme() => _watch(_themeKey).map(
        (v) => ThemeChoice.values.asNameMap()[v] ?? ThemeChoice.dark,
      );

  Future<void> setTheme(ThemeChoice choice) => _set(_themeKey, choice.name);
}
