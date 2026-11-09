import 'package:chemcal_catalogue/chemcal_catalogue.dart';
import 'package:flutter/material.dart';

import '../../app_scope.dart';
import 'entry_screen.dart';

class PackScreen extends StatefulWidget {
  const PackScreen({super.key, required this.pack});
  final CataloguePack pack;

  @override
  State<PackScreen> createState() => _PackScreenState();
}

class _PackScreenState extends State<PackScreen> {
  String _query = '';
  Stream<Set<String>>? _added;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _added ??= AppScope.of(context).formulas.watchCatalogueIds();
  }

  bool _matches(CatalogueEntry e) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return e.name.toLowerCase().contains(q) ||
        e.category.toLowerCase().contains(q) ||
        e.expression.toLowerCase().contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final entries = widget.pack.entries.where(_matches).toList();
    return Scaffold(
      appBar: AppBar(title: Text(widget.pack.title)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              key: const Key('catalogue-search'),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search this pack',
              ),
              onChanged: (q) => setState(() => _query = q),
            ),
          ),
          Expanded(
            child: StreamBuilder<Set<String>>(
              stream: _added,
              initialData: const {},
              builder: (context, snapshot) {
                final added = snapshot.data ?? const {};
                if (entries.isEmpty) {
                  return Center(child: Text('No formulas match "$_query"'));
                }
                return ListView.builder(
                  itemCount: entries.length,
                  itemBuilder: (context, i) {
                    final e = entries[i];
                    return ListTile(
                      key: Key('entry-${e.id}'),
                      title: Text(e.name),
                      subtitle: Text(
                        '${e.category}  ·  ${e.expression}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: added.contains(e.id)
                          ? const Icon(
                              Icons.check_circle,
                              semanticLabel: 'In my formulas',
                            )
                          : const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => EntryScreen(entry: e),
                        ),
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
