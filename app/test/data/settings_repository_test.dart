import 'package:chemcal/data/database.dart';
import 'package:chemcal/data/settings_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late SettingsRepository settings;

  setUp(() {
    db = AppDatabase.memory();
    settings = SettingsRepository(db);
  });
  tearDown(() => db.close());

  test('defaults: 6 significant figures, dark theme', () async {
    expect(await settings.watchSigFigs().first, 6);
    expect(await settings.watchTheme().first, ThemeChoice.dark);
  });

  test('values persist', () async {
    await settings.setSigFigs(4);
    await settings.setTheme(ThemeChoice.light);
    expect(await settings.watchSigFigs().first, 4);
    expect(await settings.watchTheme().first, ThemeChoice.light);
  });

  test('significant figures are clamped to a sensible range', () async {
    await settings.setSigFigs(0);
    expect(await settings.watchSigFigs().first, 2);
    await settings.setSigFigs(50);
    expect(await settings.watchSigFigs().first, 12);
  });

  test('an unreadable stored value falls back to the default', () async {
    await db
        .into(db.settings)
        .insertOnConflictUpdate(
          SettingsCompanion.insert(key: 'theme', value: 'purple'),
        );
    expect(await settings.watchTheme().first, ThemeChoice.dark);
  });
}
