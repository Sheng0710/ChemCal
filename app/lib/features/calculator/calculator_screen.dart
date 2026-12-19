import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../core/formula_doc.dart';
import '../../core/numbers.dart';
import '../../ui/safety.dart';
import '../editor/formula_editor_screen.dart';
import 'calculator_controller.dart';

class CalculatorScreen extends StatefulWidget {
  const CalculatorScreen({super.key, required this.doc});
  final FormulaDoc doc;

  @override
  State<CalculatorScreen> createState() => _CalculatorScreenState();
}

class _CalculatorScreenState extends State<CalculatorScreen> {
  CalculatorController? _controller;
  late FormulaDoc _doc = widget.doc;

  /// Why the formula could not be opened, when it could not (stored by an
  /// older engine that accepted it, say). Shown instead of the calculator.
  String? _openError;

  /// Bumped whenever a new controller is made, so every input row is
  /// rebuilt with fresh text fields bound to that controller. Keying on the
  /// document instead would keep stale rows when an edit is saved
  /// unchanged, because an equal document has an equal hash.
  int _generation = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller != null || _openError != null) return;
    try {
      _controller = CalculatorController(
        _doc,
        registry: AppScope.of(context).registry,
      );
    } on Object catch (e) {
      _openError = describeError(e);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _edit() async {
    final updated = await Navigator.of(context).push<FormulaDoc>(
      MaterialPageRoute(builder: (_) => FormulaEditorScreen(initial: _doc)),
    );
    if (updated == null || !mounted) return;
    final previous = _controller;
    final CalculatorController next;
    try {
      next = CalculatorController(
        updated,
        registry: AppScope.of(context).registry,
      );
      if (previous != null) next.carryOverFrom(previous);
    } on Object catch (e) {
      setState(() {
        _doc = updated;
        _openError = describeError(e);
      });
      return;
    }
    setState(() {
      _openError = null;
      _doc = updated;
      _controller = next;
      _generation++;
    });
    previous?.dispose();
  }

  Future<void> _save(CalcResult state) async {
    final controller = _controller!;
    final history = AppScope.of(context).history;
    final saved = await runGuarded(
      context,
      () => history.record(
        formula: _doc,
        unknown: controller.unknown,
        inputs: controller.lastInputs,
        result: state.result,
      ),
      failure: 'Could not save to history',
    );
    if (!saved || !mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Saved to history')));
  }

  Widget _cannotOpen(BuildContext context, String error) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(_doc.name),
        actions: [
          IconButton(
            tooltip: 'Edit formula',
            icon: const Icon(Icons.edit),
            onPressed: _edit,
          ),
        ],
      ),
      body: Padding(
        key: const Key('calculator-open-error'),
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline, size: 48, color: theme.colorScheme.error),
            const SizedBox(height: 16),
            Text(
              "This formula can't be opened: $error.",
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            const Text('Edit it to fix the problem, or delete it.'),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) {
      return _cannotOpen(context, _openError ?? 'unknown problem');
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(_doc.name),
        actions: [
          IconButton(
            key: const Key('share-formula'),
            tooltip: 'Share',
            icon: const Icon(Icons.share),
            onPressed: () => runGuarded(
              context,
              () => AppScope.of(context).sharer.shareFormula(_doc),
              failure: 'Could not share the formula',
            ),
          ),
          IconButton(
            tooltip: 'Edit formula',
            icon: const Icon(Icons.edit),
            onPressed: _edit,
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final state = controller.state;
          return Column(
            children: [
              _ResultPanel(controller: controller),
              const Divider(height: 1),
              Expanded(
                child: ListView(
                  key: ValueKey(_generation),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  children: [
                    Text(
                      _doc.expression,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (final v in _doc.variables)
                      _VariableRow(
                        key: ValueKey('row-${v.symbol}'),
                        controller: controller,
                        variable: v,
                      ),
                  ],
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: const Key('save-history'),
                      onPressed: state is CalcResult
                          ? () => _save(state)
                          : null,
                      icon: const Icon(Icons.bookmark_add_outlined),
                      label: const Text('Save to history'),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ResultPanel extends StatelessWidget {
  const _ResultPanel({required this.controller});
  final CalculatorController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = controller.state;
    final unknown = controller.unknown;
    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: switch (state) {
          CalcResult(:final result) => StreamBuilder<int>(
            stream: AppScope.of(context).settings.watchSigFigs(),
            initialData: 6,
            builder: (context, sig) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$unknown =', style: theme.textTheme.titleMedium),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: SelectableText(
                        formatWithUncertainty(
                          result.value,
                          result.uncertainty,
                          exactSigFigs: sig.data ?? 6,
                        ),
                        key: const Key('result-text'),
                        style: theme.textTheme.headlineMedium,
                      ),
                    ),
                    _UnitPicker(
                      controller: controller,
                      symbol: unknown,
                      output: true,
                    ),
                  ],
                ),
                if (result.method.name == 'numeric')
                  Text('Solved numerically', style: theme.textTheme.bodySmall),
                if (result.note != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      result.note!,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
              ],
            ),
          ),
          CalcIncomplete(:final missing) => Text(
            missing.isEmpty
                ? 'Ready'
                : 'Enter ${missing.join(', ')} to calculate $unknown',
            style: theme.textTheme.titleMedium,
          ),
          CalcError(:final message) => Row(
            children: [
              Icon(Icons.error_outline, color: theme.colorScheme.error),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            ],
          ),
        },
      ),
    );
  }
}

class _UnitPicker extends StatelessWidget {
  const _UnitPicker({
    required this.controller,
    required this.symbol,
    this.output = false,
  });
  final CalculatorController controller;
  final String symbol;

  /// True for the result panel's picker, which sets the unit the result is
  /// shown in rather than the unit the variable is typed in.
  final bool output;

  @override
  Widget build(BuildContext context) => DropdownButton<String>(
    key: Key('unit-$symbol'),
    // Spec §8: calculator controls are at least 56 dp for gloved hands.
    itemHeight: 56,
    value: output
        ? controller.outputUnit(symbol)
        : controller.input(symbol).unit,
    items: [
      for (final u in controller.unitChoices(symbol))
        DropdownMenuItem(value: u, child: Text(u == '1' ? '—' : u)),
    ],
    onChanged: (u) {
      if (u == null) return;
      output
          ? controller.setOutputUnit(symbol, u)
          : controller.setUnit(symbol, u);
    },
  );
}

class _VariableRow extends StatefulWidget {
  const _VariableRow({
    super.key,
    required this.controller,
    required this.variable,
  });
  final CalculatorController controller;
  final VariableDoc variable;

  @override
  State<_VariableRow> createState() => _VariableRowState();
}

class _VariableRowState extends State<_VariableRow> {
  late final TextEditingController _value;
  late final TextEditingController _uncertainty;
  late bool _showUncertainty;

  String get _symbol => widget.variable.symbol;

  @override
  void initState() {
    super.initState();
    final input = widget.controller.input(_symbol);
    _value = TextEditingController(text: input.valueText);
    _uncertainty = TextEditingController(text: input.uncertaintyText);
    _showUncertainty = input.uncertaintyText.isNotEmpty;
  }

  @override
  void dispose() {
    _value.dispose();
    _uncertainty.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final isUnknown = controller.unknown == _symbol;
    final label = widget.variable.name.isEmpty
        ? _symbol
        : '$_symbol  ·  ${widget.variable.name}';
    const keyboard = TextInputType.numberWithOptions(
      decimal: true,
      signed: true,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ChoiceChip(
                key: Key('chip-$_symbol'),
                label: Text(_symbol),
                selected: isUnknown,
                tooltip: isUnknown
                    ? 'Solving for $_symbol'
                    : 'Solve for $_symbol',
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 17,
                ),
                onSelected: (_) => controller.setUnknown(_symbol),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: isUnknown
                    ? Text(
                        'Solving for this',
                        style: Theme.of(context).textTheme.bodyLarge,
                      )
                    : TextField(
                        key: Key('value-$_symbol'),
                        controller: _value,
                        keyboardType: keyboard,
                        decoration: InputDecoration(labelText: label),
                        onChanged: (t) => controller.setValueText(_symbol, t),
                      ),
              ),
              if (!isUnknown) ...[
                const SizedBox(width: 8),
                _UnitPicker(controller: controller, symbol: _symbol),
                IconButton(
                  key: Key('toggle-uncertainty-$_symbol'),
                  constraints: const BoxConstraints(
                    minWidth: 56,
                    minHeight: 56,
                  ),
                  tooltip: 'Uncertainty',
                  icon: const Text('±', style: TextStyle(fontSize: 20)),
                  onPressed: () =>
                      setState(() => _showUncertainty = !_showUncertainty),
                ),
              ],
            ],
          ),
          if (!isUnknown && _showUncertainty)
            Padding(
              padding: const EdgeInsets.only(left: 72, top: 6, right: 56),
              child: TextField(
                key: Key('uncertainty-$_symbol'),
                controller: _uncertainty,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Standard uncertainty (±)',
                  helperText: 'Same unit as the value',
                ),
                onChanged: (t) => controller.setUncertaintyText(_symbol, t),
              ),
            ),
        ],
      ),
    );
  }
}
