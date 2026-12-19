import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'app_scope.dart';
import 'data/database.dart';
import 'ui/safety.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  installErrorHandlers();
  final database = AppDatabase(driftDatabase(name: 'chemcal'));
  runApp(ChemCalApp(services: AppServices(database: database)));
}
