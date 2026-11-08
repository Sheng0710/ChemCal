import 'package:chemcal/app.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the app boots to a screen titled ChemCal', (tester) async {
    await tester.pumpWidget(const ChemCalBootstrapPreview());
    expect(find.text('ChemCal'), findsWidgets);
  });
}
