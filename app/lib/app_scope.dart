import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:flutter/widgets.dart';

import 'data/database.dart';
import 'data/formula_repository.dart';
import 'data/history_repository.dart';
import 'data/settings_repository.dart';
import 'features/share/incoming_shares.dart';
import 'features/share/sharer.dart';

/// Everything a screen needs from outside itself.
class AppServices {
  AppServices({
    required this.database,
    UnitRegistry? registry,
    IncomingShares? incoming,
    Sharer? sharer,
  }) : registry = registry ?? UnitRegistry.standard(),
       incoming = incoming ?? IncomingShares(),
       sharer = sharer ?? SystemSharer(),
       formulas = FormulaRepository(database),
       history = HistoryRepository(database),
       settings = SettingsRepository(database);

  final AppDatabase database;
  final UnitRegistry registry;
  final FormulaRepository formulas;
  final HistoryRepository history;
  final SettingsRepository settings;

  /// Shared files and links delivered by Android.
  final IncomingShares incoming;

  /// Sends formulas through the system share sheet and picks files to import.
  final Sharer sharer;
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
