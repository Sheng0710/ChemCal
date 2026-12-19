import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../core/formula_doc.dart';
import '../../data/formula_repository.dart';
import '../calculator/calculator_screen.dart';
import '../catalogue/catalogue_screen.dart';
import '../share/import_coordinator.dart';
import '../editor/formula_editor_screen.dart';
import '../../ui/safety.dart';

class FormulaListScreen extends StatefulWidget {
  const FormulaListScreen({super.key});

  @override
  State<FormulaListScreen> createState() => _FormulaListScreenState();
}

class _FormulaListScreenState extends State<FormulaListScreen> {
  String _query = '';
  Stream<List<FormulaEntry>>? _stream;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _stream ??= AppScope.of(context).formulas.watchAll();
  }

  void _search(String query) => setState(() {
    _query = query;
    _stream = AppScope.of(context).formulas.watchAll(query: query);
  });

  Future<void> _open(FormulaDoc doc) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => CalculatorScreen(doc: doc)));

  Future<void> _edit([FormulaDoc? doc]) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => FormulaEditorScreen(initial: doc)),
  );

  Future<void> _confirmDelete(FormulaDoc doc) async {
    final services = AppScope.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete "${doc.name}"?'),
        content: const Text('Saved history for this formula is kept.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (!(confirmed ?? false) || !mounted) return;
    await runGuarded(
      context,
      () => services.formulas.delete(doc.id),
      failure: 'Could not delete the formula',
    );
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('ChemCal'),
        actions: [
          IconButton(
            key: const Key('import-file'),
            tooltip: 'Import a formula file',
            icon: const Icon(Icons.file_open_outlined),
            onPressed: () =>
                importFromFile(context, services.sharer.pickFileText),
          ),
          IconButton(
            key: const Key('open-catalogue'),
            tooltip: 'Catalogue',
            icon: const Icon(Icons.library_books_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const CatalogueScreen()),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _edit,
        icon: const Icon(Icons.add),
        label: const Text('New formula'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              key: const Key('formula-search'),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search formulas',
              ),
              onChanged: _search,
            ),
          ),
          Expanded(
            child: StreamBuilder<List<FormulaEntry>>(
              stream: _stream,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        'Could not load formulas: ${snapshot.error}',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final entries = snapshot.data!;
                if (entries.isEmpty) return _EmptyState(query: _query);
                return ListView.builder(
                  padding: const EdgeInsets.only(bottom: 96),
                  itemCount: entries.length,
                  itemBuilder: (context, i) {
                    final entry = entries[i];
                    if (entry.isBroken) return _BrokenTile(entry: entry);
                    final doc = entry.doc;
                    return ListTile(
                      leading: IconButton(
                        key: Key('favourite-${doc.id}'),
                        tooltip: entry.favourite ? 'Unstar' : 'Star',
                        icon: Icon(
                          entry.favourite ? Icons.star : Icons.star_border,
                        ),
                        onPressed: () => runGuarded(
                          context,
                          () => services.formulas.setFavourite(
                            doc.id,
                            !entry.favourite,
                          ),
                          failure: 'Could not update the star',
                        ),
                      ),
                      title: Text(doc.name),
                      subtitle: Text(
                        doc.expression,
                        style: const TextStyle(fontFamily: 'monospace'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => _open(doc),
                      trailing: PopupMenuButton<String>(
                        key: Key('menu-${doc.id}'),
                        onSelected: (choice) => switch (choice) {
                          'edit' => _edit(doc),
                          'share' => runGuarded(
                            context,
                            () => services.sharer.shareFormula(doc),
                            failure: 'Could not share the formula',
                          ),
                          'file' => runGuarded(
                            context,
                            () => services.sharer.shareFile(doc),
                            failure: 'Could not send the file',
                          ),
                          _ => _confirmDelete(doc),
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'edit', child: Text('Edit')),
                          PopupMenuItem(
                            value: 'share',
                            child: Text('Share link'),
                          ),
                          PopupMenuItem(
                            value: 'file',
                            child: Text('Send as file'),
                          ),
                          PopupMenuItem(value: 'delete', child: Text('Delete')),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// A stored formula that could not be read. Listed with the reason and a
/// delete action, so one damaged row never hides the rest of the list.
class _BrokenTile extends StatelessWidget {
  const _BrokenTile({required this.entry});
  final FormulaEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      leading: Icon(Icons.warning_amber, color: theme.colorScheme.error),
      title: Text(entry.name),
      subtitle: Text("Can't open: ${entry.problem}"),
      trailing: IconButton(
        key: Key('delete-broken-${entry.id}'),
        tooltip: 'Delete',
        icon: const Icon(Icons.delete_outline),
        onPressed: () => runGuarded(
          context,
          () => AppScope.of(context).formulas.delete(entry.id),
          failure: 'Could not delete it',
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.query});
  final String query;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: query.isEmpty
              ? [
                  Text('No formulas yet', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 8),
                  const Text(
                    'Tap New formula to write your first one.',
                    textAlign: TextAlign.center,
                  ),
                ]
              : [
                  Text(
                    'No formulas match "$query"',
                    style: theme.textTheme.titleMedium,
                  ),
                ],
        ),
      ),
    );
  }
}
