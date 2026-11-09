import 'package:flutter/material.dart';

import '../data/settings_repository.dart';

/// High-contrast Material 3 theme. Field use means sunlight, gloves and
/// dirty screens: contrast is raised, and buttons and the calculator's
/// controls (set on the widgets themselves) are at least 56 dp tall.
ThemeData buildTheme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF00897B),
    brightness: brightness,
    contrastLevel: 1.0,
  );
  return ThemeData(
    colorScheme: scheme,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(64, 56)),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
      isDense: false,
    ),
    listTileTheme: const ListTileThemeData(minVerticalPadding: 12),
  );
}

ThemeMode themeModeFor(ThemeChoice choice) => switch (choice) {
  ThemeChoice.dark => ThemeMode.dark,
  ThemeChoice.light => ThemeMode.light,
  ThemeChoice.system => ThemeMode.system,
};
