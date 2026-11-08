import 'package:chemcal/app_scope.dart';
import 'package:chemcal/data/database.dart';

AppServices memoryServices() => AppServices(database: AppDatabase.memory());
