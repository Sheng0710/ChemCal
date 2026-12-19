import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../core/numbers.dart';
import '../../core/share_codec.dart';
import '../../data/formula_repository.dart';
import '../../ui/safety.dart';
import 'import_service.dart';

/// Preview of a received formula: nothing is saved until the user taps Add.
class ImportScreen extends StatefulWidget {
  const ImportScreen({super.key, required SharedFormula this.shared})
    : error = null;
  const ImportScreen.error(String this.error, {super.key}) : shared = null;

  final SharedFormula? shared;
  final String? error;

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  FormulaEntry? _clash;
  bool _checked = false;
  bool _saving = false;
  ClashChoice _choice = ClashChoice.keepBoth;
  final TextEditingController _rename = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shared = widget.shared;
    if (shared != null && !_checked) {
      _checked = true;
      ImportService(AppScope.of(context).formulas)
          .clashFor(shared.doc)
          .then((clash) {
            if (mounted) setState(() => _clash = clash);
          })
          // Without the name check the import still works: Add saves under
          // a fresh id, so nothing is overwritten.
          .catchError((Object e) => debugPrint('Name check failed: $e'));
    }
  }

  @override
  void dispose() {
    _rename.dispose();
    super.dispose();
  }

  bool get _canAdd =>
      !_saving &&
      (_clash == null ||
          _choice != ClashChoice.rename ||
          _rename.text.trim().isNotEmpty);

  Future<void> _add() async {
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final saved = await ImportService(AppScope.of(context).formulas)
          .add(widget.shared!.doc, choice: _choice, newName: _rename.text);
      messenger.showSnackBar(
        SnackBar(content: Text('Added "${saved.name}" to your formulas')),
      );
      navigator.pop();
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      messenger.showSnackBar(
        SnackBar(
          content: Text('Could not add the formula. ${describeError(e)}'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final error = widget.error;
    if (error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text("Can't open this")),
        body: Padding(
          key: const Key('import-error'),
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.error_outline,
                size: 48,
                color: theme.colorScheme.error,
              ),
              const SizedBox(height: 16),
              Text(error, style: theme.textTheme.titleMedium),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Close'),
              ),
            ],
          ),
        ),
      );
    }
    final shared = widget.shared!;
    final doc = shared.doc;
    final date = shared.exportedAt.toLocal();
    return Scaffold(
      appBar: AppBar(title: const Text('Add shared formula?')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  key: const Key('import-discard'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(64, 56),
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Discard'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  key: const Key('import-add'),
                  onPressed: _canAdd ? _add : null,
                  icon: const Icon(Icons.add),
                  label: const Text('Add'),
                ),
              ),
            ],
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(doc.name, style: theme.textTheme.headlineSmall),
            if (doc.category.isNotEmpty)
              Text(doc.category, style: theme.textTheme.labelLarge),
            const SizedBox(height: 12),
            SelectableText(
              doc.expression,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 18),
            ),
            const SizedBox(height: 16),
            Text('Variables', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            for (final v in doc.variables)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  [
                    v.symbol,
                    if (v.name.isNotEmpty) '— ${v.name}',
                    '[${v.unit == '1' ? 'dimensionless' : v.unit}]',
                    if (v.defaultValue != null)
                      'default ${formatValue(v.defaultValue!)}',
                  ].join('  '),
                ),
              ),
            const SizedBox(height: 12),
            Text(
              'Shared from ChemCal ${shared.appVersion} on '
              '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
              style: theme.textTheme.bodySmall,
            ),
            if (_clash != null) ...[
              const SizedBox(height: 20),
              Text(
                'You already have a formula called "${_clash!.doc.name}".',
                style: theme.textTheme.titleMedium,
              ),
              RadioGroup<ClashChoice>(
                groupValue: _choice,
                onChanged: (c) => setState(() => _choice = c!),
                child: Column(
                  children: [
                    for (final (choice, label) in [
                      (
                        ClashChoice.keepBoth,
                        'Keep both (adds "${doc.name} (2)")',
                      ),
                      (ClashChoice.replace, 'Replace mine with this one'),
                      (ClashChoice.rename, 'Add it under another name'),
                    ])
                      RadioListTile<ClashChoice>(
                        key: Key('clash-${choice.name}'),
                        value: choice,
                        title: Text(label),
                      ),
                  ],
                ),
              ),
              if (_choice == ClashChoice.rename)
                TextField(
                  key: const Key('import-rename-field'),
                  controller: _rename,
                  decoration: const InputDecoration(labelText: 'New name'),
                  onChanged: (_) => setState(() {}),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
