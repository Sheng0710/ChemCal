import 'package:flutter/material.dart';

import 'app_scope.dart';
import 'data/settings_repository.dart';
import 'features/home/formula_list_screen.dart';
import 'ui/theme.dart';

class ChemCalApp extends StatelessWidget {
  const ChemCalApp({super.key, required this.services});

  final AppServices services;

  @override
  Widget build(BuildContext context) => AppScope(
        services: services,
        child: StreamBuilder<ThemeChoice>(
          stream: services.settings.watchTheme(),
          initialData: ThemeChoice.dark,
          builder: (context, snapshot) => MaterialApp(
            title: 'ChemCal',
            debugShowCheckedModeBanner: false,
            theme: buildTheme(Brightness.light),
            darkTheme: buildTheme(Brightness.dark),
            themeMode: themeModeFor(snapshot.data ?? ThemeChoice.dark),
            home: const FormulaListScreen(),
          ),
        ),
      );
}
