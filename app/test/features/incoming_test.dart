import 'package:chemcal/app.dart';
import 'package:chemcal/core/formula_doc.dart';
import 'package:chemcal/core/share_codec.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/test_services.dart';

const channel = MethodChannel('chemcal/incoming');
const doc = FormulaDoc(
  id: 's',
  name: 'Doubling',
  expression: 'y = 2 * x',
  variables: [
    VariableDoc(symbol: 'y', unit: '1'),
    VariableDoc(symbol: 'x', unit: '1'),
  ],
);

Future<void> settle(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a link that launched the app opens the import preview', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final link = encodeShareLink(doc);
    messenger.setMockMethodCallHandler(
      channel,
      (call) async =>
          call.method == 'takeInitial' ? {'text': 'Look: $link'} : null,
    );
    final services = memoryServices();
    await tester.pumpWidget(ChemCalApp(services: services));
    await settle(tester);
    expect(find.text('Add shared formula?'), findsOneWidget);
    expect(find.text('Doubling'), findsWidgets);

    // A later share while the app is open.
    await messenger.handlePlatformMessage(
      'chemcal/incoming',
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('incoming', {
          'error': 'The shared file could not be read.',
        }),
      ),
      (_) {},
    );
    await settle(tester);
    expect(find.textContaining('could not be read'), findsOneWidget);

    messenger.setMockMethodCallHandler(channel, null);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(services.database.close);
  });

  testWidgets('a normal launch shows the home screen', (tester) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    final services = memoryServices();
    await tester.pumpWidget(ChemCalApp(services: services));
    await settle(tester);
    expect(find.text('No formulas yet'), findsOneWidget);
    messenger.setMockMethodCallHandler(channel, null);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(services.database.close);
  });
}
