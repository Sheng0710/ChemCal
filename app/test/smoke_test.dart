import 'package:chemcal/app.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_services.dart';

void main() {
  testWidgets('the app boots to the formula list', (tester) async {
    final services = memoryServices();
    await tester.pumpWidget(ChemCalApp(services: services));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    expect(find.text('ChemCal'), findsOneWidget);
    expect(find.text('No formulas yet'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(services.database.close);
  });
}
