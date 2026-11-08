import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:flutter/widgets.dart';

import 'data/database.dart';
import 'data/formula_repository.dart';
import 'data/history_repository.dart';
import 'data/settings_repository.dart';

/// Everything a screen needs from outside itself.
class AppServices {
  AppServices({required this.database, UnitRegistry? registry})
      : registry = registry ?? UnitRegistry.standard(),
        formulas = FormulaRepository(database),
        history = HistoryRepository(database),
        settings = SettingsRepository(database);

  final AppDatabase database;
  final UnitRegistry registry;
  final FormulaRepository formulas;
  final HistoryRepository history;
  final SettingsRepository settings;
}

class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.services, required super.child});

  final AppServices services;

  static AppServices of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope is missing above this widget');
    return scope!.services;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) => services != oldWidget.services;
}
