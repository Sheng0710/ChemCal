import 'package:chemcal_catalogue/chemcal_catalogue.dart';
import 'package:flutter/material.dart';

import 'pack_screen.dart';

/// The built-in packs. Nothing here is in the user's list until they add
/// it from an entry's page.
class CatalogueScreen extends StatelessWidget {
  const CatalogueScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Catalogue')),
    body: ListView(
      children: [
        for (final pack in cataloguePacks)
          ListTile(
            key: Key('pack-${pack.key}'),
            title: Text(pack.title),
            subtitle: Text('${pack.entries.length} formulas'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => PackScreen(pack: pack)),
            ),
          ),
      ],
    ),
  );
}
