import 'package:chemcal_catalogue/chemcal_catalogue.dart';
import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../core/catalogue_adapter.dart';
import '../../core/numbers.dart';
import '../../ui/safety.dart';

class EntryScreen extends StatefulWidget {
  const EntryScreen({super.key, required this.entry});
  final CatalogueEntry entry;

  @override
  State<EntryScreen> createState() => _EntryScreenState();
}

class _EntryScreenState extends State<EntryScreen> {
  Stream<Set<String>>? _added;
  bool _saving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _added ??= AppScope.of(context).formulas.watchCatalogueIds();
  }

  Future<void> _add() async {
    setState(() => _saving = true);
    final services = AppScope.of(context);
    final added = await runGuarded(
      context,
      () => services.formulas.save(formulaDocFromCatalogue(widget.entry)),
      failure: 'Could not add "${widget.entry.name}"',
    );
    if (!mounted) return;
    // Always re-enable the button, so a failed add can be retried.
    setState(() => _saving = false);
    if (!added) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Added "${widget.entry.name}" to your formulas')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.entry;
    final theme = Theme.of(context);
    final ex = e.example;
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 6),
      child: Text(text, style: theme.textTheme.titleMedium),
    );
    return Scaffold(
      appBar: AppBar(title: Text(e.name)),
      // Pinned so it is reachable without scrolling past the citation.
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: StreamBuilder<Set<String>>(
            stream: _added,
            initialData: const {},
            builder: (context, snapshot) {
              final added = (snapshot.data ?? const {}).contains(e.id);
              return FilledButton.icon(
                key: const Key('add-entry'),
                onPressed: added || _saving ? null : _add,
                icon: Icon(added ? Icons.check : Icons.add),
                label: Text(added ? 'In my formulas' : 'Add to my formulas'),
              );
            },
          ),
        ),
      ),
      // A short, fixed set of sections: built eagerly so every part exists.
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(e.category, style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            SelectableText(
              e.expression,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 18),
            ),
            heading('Variables'),
            for (final v in e.variables)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  '${v.symbol}  —  ${v.name.isEmpty ? '' : v.name}  [${v.unit == '1' ? 'dimensionless' : v.unit}]',
                ),
              ),
            heading('Validity'),
            Text(e.validity),
            heading('Source'),
            Text(e.citation),
            heading('Worked example'),
            for (final input in ex.inputs.entries)
              Text(
                '${input.key} = ${formatValue(input.value.value, sigFigs: 8)} ${input.value.unit}',
              ),
            const SizedBox(height: 4),
            Text(
              '${ex.unknown} = ${formatValue(ex.expected, sigFigs: 6)} ${ex.unit == '1' ? '' : ex.unit}',
              style: theme.textTheme.titleMedium,
            ),
          ],
        ),
      ),
    );
  }
}
