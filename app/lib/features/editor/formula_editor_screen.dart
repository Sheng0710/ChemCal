import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../core/formula_doc.dart';
import '../../core/numbers.dart';
import '../../ui/safety.dart';
import 'editor_controller.dart';

const List<String> _keypad = [
  '^',
  '*',
  '/',
  '(',
  ')',
  'sqrt(',
  'ln(',
  'exp(',
  'log10(',
  'MW("")',
  'inUnit(',
];

class FormulaEditorScreen extends StatefulWidget {
  const FormulaEditorScreen({super.key, this.initial});
  final FormulaDoc? initial;

  @override
  State<FormulaEditorScreen> createState() => _FormulaEditorScreenState();
}

class _FormulaEditorScreenState extends State<FormulaEditorScreen> {
  EditorController? _editor;
  late final TextEditingController _name = TextEditingController(
    text: widget.initial?.name,
  );
  late final TextEditingController _category = TextEditingController(
    text: widget.initial?.category,
  );
  late final TextEditingController _expression = TextEditingController(
    text: widget.initial?.expression,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _editor ??= EditorController(
      initial: widget.initial,
      registry: AppScope.of(context).registry,
    );
  }

  @override
  void dispose() {
    _editor?.dispose();
    _name.dispose();
    _category.dispose();
    _expression.dispose();
    super.dispose();
  }

  void _insert(String snippet) {
    final text = _expression.text;
    final selection = _expression.selection;
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;
    final next = text.replaceRange(start, end, snippet);
    // Place the cursor inside MW("") so the formula can be typed straight away.
    final cursor = start + (snippet == 'MW("")' ? 4 : snippet.length);
    _expression.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: cursor),
    );
    _editor!.setExpression(next);
  }

  Future<bool> _confirmDiscard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard changes?'),
        content: const Text('Your edits to this formula have not been saved.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep editing'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    return discard ?? false;
  }

  Future<void> _save() async {
    final services = AppScope.of(context);
    final editor = _editor!;
    if (!editor.isValid) return;
    final doc = editor.build();
    final saved = await runGuarded(
      context,
      () => services.formulas.save(doc),
      failure: 'Could not save the formula',
    );
    if (saved && mounted) Navigator.of(context).pop(doc);
  }

  @override
  Widget build(BuildContext context) {
    final editor = _editor!;
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: editor,
      // Back gestures and the back button ask before throwing away unsaved
      // work. Saving pops with Navigator.pop, which PopScope does not block.
      builder: (context, _) => PopScope(
        canPop: !editor.isDirty,
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop) return;
          final navigator = Navigator.of(context);
          if (await _confirmDiscard()) navigator.pop();
        },
        child: Scaffold(
          appBar: AppBar(
            title: Text(editor.isEditing ? 'Edit formula' : 'New formula'),
            actions: [
              IconButton(
                key: const Key('editor-save'),
                tooltip: 'Save',
                icon: const Icon(Icons.check),
                onPressed: editor.isValid ? _save : null,
              ),
            ],
          ),
          // A Column in a scroll view builds every field, unlike a lazy
          // ListView, so variable cards below the fold always exist.
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  key: const Key('editor-name'),
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Name'),
                  onChanged: editor.setName,
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('editor-category'),
                  controller: _category,
                  decoration: const InputDecoration(
                    labelText: 'Category (optional)',
                  ),
                  onChanged: editor.setCategory,
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('editor-expression'),
                  controller: _expression,
                  autocorrect: false,
                  enableSuggestions: false,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 18),
                  decoration: const InputDecoration(
                    labelText: 'Formula',
                    hintText: 'Re = rho * v * D / mu',
                  ),
                  onChanged: editor.setExpression,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final k in _keypad)
                      ActionChip(
                        label: Text(
                          k,
                          style: const TextStyle(fontFamily: 'monospace'),
                        ),
                        onPressed: () => _insert(k),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  key: const Key('editor-status'),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: editor.isValid
                        ? theme.colorScheme.primaryContainer
                        : theme.colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    editor.problem ?? 'Ready to save',
                    style: TextStyle(
                      color: editor.isValid
                          ? theme.colorScheme.onPrimaryContainer
                          : theme.colorScheme.onErrorContainer,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                if (editor.variables.isNotEmpty)
                  Text('Variables', style: theme.textTheme.titleMedium),
                for (final v in editor.variables)
                  _VariableCard(
                    key: ValueKey('card-${v.symbol}'),
                    editor: editor,
                    variable: v,
                  ),
                const SizedBox(height: 8),
                Text(
                  'Use ΔK or Δ°C for a temperature difference, and K or °C for a temperature.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _VariableCard extends StatefulWidget {
  const _VariableCard({
    super.key,
    required this.editor,
    required this.variable,
  });
  final EditorController editor;
  final VariableDoc variable;

  @override
  State<_VariableCard> createState() => _VariableCardState();
}

class _VariableCardState extends State<_VariableCard> {
  late final TextEditingController _name = TextEditingController(
    text: widget.variable.name,
  );
  late final TextEditingController _unit = TextEditingController(
    text: widget.variable.unit,
  );
  late final TextEditingController _default = TextEditingController(
    text: widget.variable.defaultValue == null
        ? ''
        : formatValue(widget.variable.defaultValue!, sigFigs: 15, plain: true),
  );
  late final TextEditingController _uncertainty = TextEditingController(
    text: widget.variable.defaultUncertainty == 0
        ? ''
        : formatValue(
            widget.variable.defaultUncertainty,
            sigFigs: 15,
            plain: true,
          ),
  );
  String? _unitError;

  String get _symbol => widget.variable.symbol;

  @override
  void dispose() {
    _name.dispose();
    _unit.dispose();
    _default.dispose();
    _uncertainty.dispose();
    super.dispose();
  }

  void _setUnit(String text) {
    final registry = AppScope.of(context).registry;
    String? error;
    try {
      registry.parse(text.trim().isEmpty ? '1' : text.trim());
    } on ChemCalError catch (e) {
      error = e.message.startsWith('unknown unit') ? 'Unknown unit' : e.message;
    } on Object {
      error = 'Unknown unit';
    }
    setState(() => _unitError = error);
    widget.editor.updateVariable(
      _symbol,
      (v) => v.copyWith(unit: text.trim().isEmpty ? '1' : text.trim()),
    );
  }

  @override
  Widget build(BuildContext context) {
    const numeric = TextInputType.numberWithOptions(
      decimal: true,
      signed: true,
    );
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _symbol,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: Key('var-name-$_symbol'),
                    controller: _name,
                    decoration: const InputDecoration(labelText: 'Description'),
                    onChanged: (t) => widget.editor.updateVariable(
                      _symbol,
                      (v) => v.copyWith(name: t),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 130,
                  child: TextField(
                    key: Key('var-unit-$_symbol'),
                    controller: _unit,
                    autocorrect: false,
                    decoration: InputDecoration(
                      labelText: 'Unit',
                      errorText: _unitError,
                    ),
                    onChanged: _setUnit,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: Key('var-default-$_symbol'),
                    controller: _default,
                    keyboardType: numeric,
                    decoration: InputDecoration(
                      labelText: 'Default value',
                      errorText:
                          widget.editor.fieldError('default-$_symbol') == null
                          ? null
                          : 'Not a valid number',
                    ),
                    onChanged: (t) =>
                        widget.editor.setDefaultValueText(_symbol, t),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    key: Key('var-uncertainty-$_symbol'),
                    controller: _uncertainty,
                    keyboardType: numeric,
                    decoration: InputDecoration(
                      labelText: 'Default ±',
                      errorText:
                          widget.editor.fieldError('uncertainty-$_symbol') ==
                              null
                          ? null
                          : 'Not a valid uncertainty',
                    ),
                    onChanged: (t) =>
                        widget.editor.setDefaultUncertaintyText(_symbol, t),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
