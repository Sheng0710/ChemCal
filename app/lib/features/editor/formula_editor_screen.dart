import 'package:flutter/material.dart';

import '../../core/formula_doc.dart';

class FormulaEditorScreen extends StatelessWidget {
  const FormulaEditorScreen({super.key, this.initial});
  final FormulaDoc? initial;

  @override
  Widget build(BuildContext context) =>
      Scaffold(appBar: AppBar(title: Text(initial == null ? 'New formula' : 'Edit formula')));
}
