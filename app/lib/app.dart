import 'dart:async';

import 'package:flutter/material.dart';

import 'app_scope.dart';
import 'data/settings_repository.dart';
import 'features/home/formula_list_screen.dart';
import 'features/share/import_coordinator.dart';
import 'features/share/incoming_shares.dart';
import 'ui/theme.dart';

/// The application root. Owns the navigator so that a formula shared into
/// the app (at launch or while it is open) can open the import preview.
class ChemCalApp extends StatefulWidget {
  const ChemCalApp({super.key, required this.services});
  final AppServices services;
  @override
  State<ChemCalApp> createState() => _ChemCalAppState();
}

class _ChemCalAppState extends State<ChemCalApp> {
  final _navigator = GlobalKey<NavigatorState>();
  late final ImportCoordinator _imports = ImportCoordinator(_navigator);
  StreamSubscription<IncomingPayload>? _subscription;

  @override
  void initState() {
    super.initState();
    final incoming = widget.services.incoming..start();
    _subscription = incoming.stream.listen(_imports.handle);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final initial = await incoming.takeInitial();
      if (initial != null && mounted) await _imports.handle(initial);
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppScope(
    services: widget.services,
    child: StreamBuilder<ThemeChoice>(
      stream: widget.services.settings.watchTheme(),
      initialData: ThemeChoice.dark,
      builder: (context, snapshot) => MaterialApp(
        navigatorKey: _navigator,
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
