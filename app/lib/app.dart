import 'package:flutter/material.dart';

/// Placeholder root used only until Task 8 replaces it with the real
/// application widget. Kept so the scaffold has a testable entry point.
class ChemCalBootstrapPreview extends StatelessWidget {
  const ChemCalBootstrapPreview({super.key});

  @override
  Widget build(BuildContext context) => const MaterialApp(
        title: 'ChemCal',
        home: Scaffold(body: Center(child: Text('ChemCal'))),
      );
}
