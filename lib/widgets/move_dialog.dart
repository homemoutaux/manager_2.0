import 'package:flutter/material.dart';
import '../services/firestore_service.dart';

class MoveTarget {
  final String collection;       // '1'..'10'
  final String? rubriqueId;      // dossier (rubrique) de destination (null => créer)
  final String? pageId;          // sous-dossier (item type 'page') (null => créer/aucun)
  final String? newRubriqueTitle;
  final String? newPageTitle;

  const MoveTarget({
    required this.collection,
    this.rubriqueId,
    this.pageId,
    this.newRubriqueTitle,
    this.newPageTitle,
  });
}

class MoveDialog extends StatefulWidget {
  final Color baseColor;
  final String? preselectCollection; // ex: page courante '7'
  const MoveDialog({super.key, required this.baseColor, this.preselectCollection});

  @override
  State<MoveDialog> createState() => _MoveDialogState();
}

class _MoveDialogState extends State<MoveDialog> {
  final service = FirestoreService();

  String? selectedCollection;   // '1'..'10'
  String? selectedRubriqueId;   // id de la rubrique choisie
  String? selectedPageId;       // id du sous-dossier (item type 'page')

  String? newRubriqueTitle;     // si on veut créer un dossier
  String? newPageTitle;         // si on veut créer un sous-dossier

  List<Map<String,String>> rubriques = [];
  List<Map<String,String>> subfolders = [];

  // Mode "toutes pages"
  bool _allPages = false;
  List<Map<String,String>> rubriquesAllPages = [];

  String? _error;

  @override
  void initState() {
    super.initState();
    selectedCollection = widget.preselectCollection;
  }

  List<DropdownMenuItem<String>> _pageItems() {
    return List.generate(10, (i) => '${i+1}').map((id) {
      final label = 'Page $id';
      return DropdownMenuItem<String>(value: id, child: Text('$id • $label'));
    }).toList();
  }

  Future<void> _loadRubriques() async {
    try {
      if (selectedCollection == null) return;
      rubriques = await service.listRubriquesMaps(selectedCollection!);
      _error = null;
      setState((){});
    } catch (_) {
      _error = 'Impossible de charger les dossiers (hors-ligne ?)';
      setState((){});
    }
  }

  Future<void> _loadSubfolders() async {
    try {
      if (selectedCollection == null || selectedRubriqueId == null) { subfolders = []; setState((){}); return; }
      subfolders = await service.listSubfolders(selectedCollection!, selectedRubriqueId!);
      _error = null;
      setState((){});
    } catch (_) {
      _error = 'Impossible de charger les sous-dossiers (hors-ligne ?)';
      setState((){});
    }
  }

  Future<void> _loadAllRubriques() async {
    try {
      rubriquesAllPages.clear();
      for (var i = 1; i <= 10; i++) {
        final coll = '$i';
        final list = await service.listRubriquesMaps(coll);
        rubriquesAllPages.addAll(list.map((r) => {
          'id': r['id']!,
          'title': 'Page $coll • ${r['title'] ?? 'Sans titre'}',
          'collection': coll,
        }));
      }
      _error = null;
      setState((){});
    } catch (_) {
      _error = 'Impossible de charger les dossiers (toutes pages).';
      setState((){});
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Déplacer vers…'),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Toggle "toutes pages"
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Afficher les dossiers de toutes les pages'),
              value: _allPages,
              onChanged: (v) async {
                setState(() {
                  _allPages = v;
                  selectedCollection = v ? null : selectedCollection;
                  selectedRubriqueId = null;
                  selectedPageId = null;
                  newRubriqueTitle = null;
                  newPageTitle = null;
                  rubriques = [];
                  subfolders = [];
                });
                if (v) await _loadAllRubriques();
              },
            ),
            const SizedBox(height: 8),

            if (!_allPages) ...[
              DropdownButtonFormField<String>(
                decoration: const InputDecoration(labelText: 'Page', border: OutlineInputBorder()),
                value: selectedCollection,
                items: _pageItems(),
                onChanged: (v) async {
                  setState(() {
                    selectedCollection = v;
                    selectedRubriqueId = null;
                    selectedPageId = null;
                    newRubriqueTitle = null;
                    newPageTitle = null;
                    rubriques = [];
                    subfolders = [];
                  });
                  await _loadRubriques();
                },
              ),
              const SizedBox(height: 12),
            ],

            // --- Choix du dossier (rubrique) ---
            DropdownButtonFormField<String?>(
              decoration: const InputDecoration(labelText: 'Dossier de destination (rubrique)', border: OutlineInputBorder()),
              value: selectedRubriqueId,
              items: [
                const DropdownMenuItem(value: null, child: Text('— Créer un nouveau dossier —')),
                ...(!_allPages
                  ? rubriques.map((r) => DropdownMenuItem(value: r['id'], child: Text(r['title']!)))
                  : rubriquesAllPages.map((r) => DropdownMenuItem(
                      value: '${r['collection']}|${r['id']}',
                      child: Text(r['title']!),
                    ))),
              ],
              onChanged: (v) async {
                // maj collection/rubrique et charger immédiatement les sous-dossiers
                if (_allPages && v != null) {
                  final parts = v.split('|'); // 'collection|rubriqueId'
                  if (parts.length == 2) {
                    selectedCollection = parts[0];
                    selectedRubriqueId = parts[1];
                  } else {
                    selectedRubriqueId = v;
                  }
                } else {
                  selectedRubriqueId = v;
                }
                selectedPageId = null;
                newPageTitle = null;
                subfolders = [];
                setState(() {});
                if (selectedRubriqueId != null) await _loadSubfolders();
              },
            ),
            const SizedBox(height: 12),

            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_error!, style: const TextStyle(color: Colors.red)),
              ),

            // --- Création d'un dossier si aucun choisi ---
            if (selectedRubriqueId == null) ...[
              TextField(
                decoration: const InputDecoration(labelText: 'Titre du nouveau dossier', border: OutlineInputBorder()),
                onChanged: (v) => newRubriqueTitle = v,
              ),
            ] else ...[
              // --- Choix du sous-dossier (page) ---
              DropdownButtonFormField<String?>(
                decoration: const InputDecoration(labelText: 'Sous-dossier (dans la rubrique)', border: OutlineInputBorder()),
                value: selectedPageId,
                items: [
                  const DropdownMenuItem(value: null, child: Text('— Aucun / Créer —')),
                  ...subfolders.map((s) => DropdownMenuItem(value: s['id'], child: Text(s['title']!))),
                ],
                onChanged: (v) => setState(() => selectedPageId = v),
              ),
              const SizedBox(height: 12),
              if (selectedPageId == null) TextField(
                decoration: const InputDecoration(labelText: 'Titre du nouveau sous-dossier', border: OutlineInputBorder()),
                onChanged: (v) => newPageTitle = v,
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
        ElevatedButton.icon(
          icon: const Icon(Icons.drive_file_move),
          label: const Text('Déplacer'),
          onPressed: () {
            if (selectedCollection == null) return;
            final target = MoveTarget(
              collection: selectedCollection!,
              rubriqueId: selectedRubriqueId,
              pageId: selectedPageId,
              newRubriqueTitle: newRubriqueTitle,
              newPageTitle: newPageTitle,
            );
            if (!context.mounted) return;
            Navigator.pop(context, target);
          },
        ),
      ],
    );
  }
}
