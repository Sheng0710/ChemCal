import 'package:flutter/material.dart';

import '../../core/formula_doc.dart';

class CalculatorScreen extends StatelessWidget {
  const CalculatorScreen({super.key, required this.doc});
  final FormulaDoc doc;

  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: Text(doc.name)));
}
