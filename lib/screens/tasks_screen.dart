// lib/screens/tasks_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kDebugMode; // pour afficher le bouton migration en debug
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/na_app_bar.dart';
import '../services/firestore_service.dart';
import '../assistant_manager_module.dart';
import 'colors_customization_screen.dart';

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirestoreService _service = FirestoreService();

  // Couleurs
  Color pageColor = Colors.green;
  Color textOnColor = Colors.white;

  // Titre AppBar dynamique
  String _titleLabel = 'Tâches';

  @override
  void initState() {
    super.initState();
    _loadCustomColors();
    _loadTitleLabel();
  }

  Future<void> _loadTitleLabel() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _titleLabel = prefs.getString('label_tasks')?.trim().isNotEmpty == true
          ? prefs.getString('label_tasks')!.trim()
          : 'Tâches';
    });
  }

  Future<void> _loadCustomColors() async {
    final prefs = await SharedPreferences.getInstance();
    final sBg = prefs.getString('color_tasks');
    final sTx = prefs.getString('textcolor_tasks');
    setState(() {
      if (sBg != null) {
        try {
          pageColor = Color(int.parse(sBg));
        } catch (_) {}
      }
      if (sTx != null) {
        try {
          textOnColor = Color(int.parse(sTx));
        } catch (_) {}
      }
    });
  }

  Future<void> _openColorCustomization() async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ColorsCustomizationScreen(
          focusKey: 'tasks',
          currentColor: pageColor,
        ),
      ),
    );
    if (changed == true) await _loadCustomColors();
  }

  // ---------------------------
  //  “+” = Assistant (solutions + dictée) -> enregistre dans tasks
  // ---------------------------
  void _openAssistant() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => SituationAssistantSheet(
        onValidated: (res) async {
          // Titre
          final title = (res.scenario.scenario.trim().isEmpty)
              ? 'Note'
              : res.scenario.scenario.trim();

          // Corps : version choisie en premier, puis annexe + dictée
          final chosen = res.selectedVersion == AdviceVersion.long
              ? res.renderedLong
              : res.renderedShort;
          final other  = res.selectedVersion == AdviceVersion.long
              ? res.renderedShort
              : res.renderedLong;

          final body = StringBuffer()
            ..writeln(chosen.trim())
            ..writeln('\n---\n')
            ..writeln('### Annexe — Autre format')
            ..writeln(other.trim())
            ..writeln('\n---\n')
            ..writeln('### Dictée')
            ..writeln(res.originalText.trim());

          final now = FieldValue.serverTimestamp();
          await _db.collection('tasks').add({
            'title': title,
            'titre': title,
            'content': body.toString(),
            'texte': body.toString(),
            'text': body.toString(),
            'body': body.toString(),

            // stocker les deux versions pour ré-usage/export
            'advice_short': res.renderedShort,
            'advice_long': res.renderedLong,
            'advice_selected': res.selectedVersion == AdviceVersion.long ? 'long' : 'short',

            'originalText': res.originalText,
            'archived': false,
            'deleted': false,
            'type': 'note',
            'createdAt': now,
            'updatedAt': now,
          });

          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Note (Courte + Longue + Dictée) enregistrée dans Tâches.')),
          );
        },
      ),
    );
  }

  // ---------------------------
  //  Actions archive / corbeille (identiques aux autres pages)
  // ---------------------------
  Future<void> _archive(String id) async {
    await _service.archiveTask('tasks', id);
  }

  Future<void> _trash(String id) async {
    await _service.softDeleteTask('tasks', id);
  }

  // ---------------------------
  //  Déplacer vers une Page (1..10) / Rubrique / Sous-dossier (page)
  //  -> copie intégrale du contenu en item 'note' + couleurs de secours
  // ---------------------------
  Future<void> _move(String id) async {
    // 1) Charger la source
    final srcRef = _db.collection('tasks').doc(id);
    final snap = await srcRef.get();
    if (!snap.exists) return;
    final data = Map<String, dynamic>.from((snap.data() ?? {}) as Map);

    // Normaliser titre + contenu
    final title = (data['title'] ?? data['titre'] ?? 'Note').toString().trim();
    String content =
        (data['content'] ?? data['texte'] ?? data['text'] ?? data['body'] ?? '')
            .toString();

    // Si le corps est vide mais qu’on a advice/originalText, on reconstruit
    if (content.trim().isEmpty &&
        (data['advice'] != null || data['originalText'] != null)) {
      final advice = (data['advice'] ?? '').toString().trim();
      final original = (data['originalText'] ?? '').toString().trim();
      content =
          '${advice.isEmpty ? '' : '$advice\n\n'}— — —\nDictée :\n$original';
    }

    // 2) Choisir destination
    final dest = await _askMoveDestination(context);
    if (dest == null) return;

    final collection = dest['collection']!;
    String? rubriqueId = dest['rubriqueId']; // peut être null (création)
    final pageId = dest['pageId']; // sous-dossier optionnel

    // Si racine et demande de créer une rubrique
    if (rubriqueId == null || rubriqueId.isEmpty) {
      final createdId = await _createRubriqueFlow(context, collection);
      if (createdId == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Déplacement annulé (aucun dossier sélectionné).'),
          ),
        );
        return;
      }
      rubriqueId = createdId;
    }

    // 3) Écrire la note comme item 'note' dans la rubrique cible
    final itemsPath = '$collection/$rubriqueId/items';
    final itemsCol = _db.collection(itemsPath);

    final itemData = <String, dynamic>{
      'title': title.isEmpty ? 'Sans titre' : title,
      'content': content,
      'texte': content,
      'text': content,
      'body': content,
      'type': 'note', // ✅ rendu note (et non inline)

      // ✅ couleurs de secours lisibles pour les viewers qui les utilisent
      'backgroundColor': 0xFFFFFFFF, // blanc
      'textColor': 0xFF111111, // quasi noir

      'deleted': false,
      'archived': false,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
      if (pageId != null && pageId.isNotEmpty) 'parentPageId': pageId,

      // trace d’origine
      'fromCollection': 'tasks',
      'origin': 'tasks',
    };

    await itemsCol.add(itemData);

    // 4) Supprimer la source
    await srcRef.delete();

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Note déplacée vers $collection${rubriqueId.isNotEmpty ? " / $rubriqueId" : ""}.',
        ),
      ),
    );
  }

  /// UI : Sélecteur Page (1..10) -> Rubrique -> Sous-dossier (page)
  /// Retourne {'collection': String, 'rubriqueId': String?, 'pageId': String?}
  Future<Map<String, String?>?> _askMoveDestination(BuildContext context) async {
    String? selectedCollection;
    String? selectedRubriqueId;
    String? selectedPageId;

    List<Map<String, String>> topPages = [];
    List<Map<String, String>> rubriques = [];
    List<Map<String, String>> pages = [];

    topPages = await _loadFixedTopLevelPagesUsingLabelsExact();
    if (topPages.isEmpty) {
      if (!context.mounted) return null;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Aucune page 1–10 trouvée.')),
      );
      return null;
    }

    return showDialog<Map<String, String?>?>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setSB) => AlertDialog(
          title: const Text('Déplacer vers…'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Page 1..10
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Page (1–10)',
                    border: OutlineInputBorder(),
                  ),
                  value: selectedCollection,
                  items: topPages
                      .map((p) => DropdownMenuItem(
                            value: p['id'],
                            child: Text(p['label'] ?? p['id']!),
                          ))
                      .toList(),
                  onChanged: (v) async {
                    setSB(() {
                      selectedCollection = v;
                      selectedRubriqueId = null;
                      selectedPageId = null;
                      rubriques = [];
                      pages = [];
                    });
                    if (v != null) {
                      rubriques = await _loadRubriques(v);
                      setSB(() {});
                    }
                  },
                ),
                const SizedBox(height: 12),

                // Rubrique (dossier)
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Dossier (rubrique)',
                    border: OutlineInputBorder(),
                  ),
                  value: selectedRubriqueId,
                  items: [
                    const DropdownMenuItem(
                        value: null, child: Text('— Aucun (créer)… —')),
                    ...rubriques.map((r) => DropdownMenuItem(
                          value: r['id'],
                          child: Text(r['title']!),
                        )),
                  ],
                  onChanged: (v) async {
                    setSB(() {
                      selectedRubriqueId = v;
                      selectedPageId = null;
                      pages = [];
                    });
                    if (v != null && selectedCollection != null) {
                      pages = await _loadSubfolders(selectedCollection!, v);
                      setSB(() {});
                    }
                  },
                ),
                const SizedBox(height: 12),

                // Sous-dossier (page) — optionnel
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Sous-dossier (page) — optionnel',
                    border: OutlineInputBorder(),
                  ),
                  value: selectedPageId,
                  items: [
                    const DropdownMenuItem(value: null, child: Text('— Aucun —')),
                    ...pages.map((p) => DropdownMenuItem(
                          value: p['id'],
                          child: Text(p['title']!),
                        )),
                  ],
                  onChanged: (v) => setSB(() => selectedPageId = v),
                ),

                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () async {
                      if (selectedCollection == null) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text('Choisis d’abord une page 1–10.')),
                        );
                        return;
                      }
                      final id =
                          await _createRubriqueFlow(context, selectedCollection!);
                      if (id != null) {
                        rubriques = await _loadRubriques(selectedCollection!);
                        setSB(() {
                          selectedRubriqueId = id;
                        });
                        pages =
                            await _loadSubfolders(selectedCollection!, id);
                        setSB(() {});
                      }
                    },
                    icon: const Icon(Icons.create_new_folder_outlined),
                    label:
                        const Text('Créer une rubrique dans la page choisie'),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, null),
                child: const Text('Annuler')),
            FilledButton(
              onPressed: (selectedCollection == null)
                  ? null
                  : () => Navigator.pop<Map<String, String?>>(context, {
                        'collection': selectedCollection,
                        'rubriqueId': selectedRubriqueId,
                        'pageId': selectedPageId,
                      }),
              child: const Text('Déplacer'),
            ),
          ],
        ),
      ),
    );
  }

  /// Création d’une rubrique (dossier) à la racine d’une page 1..10
  Future<String?> _createRubriqueFlow(
      BuildContext context, String collection) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('Créer un dossier (rubrique)'),
            content: TextField(
              controller: ctrl,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Nom du dossier',
                border: OutlineInputBorder(),
              ),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Annuler')),
              FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Créer')),
            ],
          ),
        ) ??
        false;
    if (!ok) return null;

    final ref = await _db.collection(collection).add({
      'title': ctrl.text.trim().isEmpty ? 'Sans titre' : ctrl.text.trim(),
      'deleted': false,
      'archived': false,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  // === Helpers de chargement (mêmes principes que dans tes pages 1..10) ===
  Future<List<Map<String, String>>> _loadFixedTopLevelPagesUsingLabelsExact() async {
    final List<Map<String, String>> result = [];
    final col = _db.collection('labels');
    for (int i = 1; i <= 10; i++) {
      final id = i.toString();
      final doc = await col.doc(id).get();
      String label = 'Page $i';
      if (doc.exists) {
        final data = doc.data();
        if (data != null) {
          final l1 = (data['label'] ?? '').toString().trim();
          final l2 = (data['title'] ?? '').toString().trim();
          final l3 = (data['name'] ?? '').toString().trim();
          final firstNonEmpty =
              [l1, l2, l3].firstWhere((s) => s.isNotEmpty, orElse: () => '');
          if (firstNonEmpty.isNotEmpty) label = firstNonEmpty;
        }
      }
      result.add({'id': id, 'label': label});
    }
    return result;
  }

  Future<List<Map<String, String>>> _loadRubriques(String collectionName) async {
    final q = await _db
        .collection(collectionName)
        .where('deleted', isEqualTo: false)
        .where('archived', isEqualTo: false)
        .orderBy('createdAt', descending: false)
        .get();

    return q.docs.map((d) {
      final m = d.data();
      final title = (m['title'] as String?) ?? 'Sans titre';
      return {'id': d.id, 'title': title};
    }).toList();
  }

  Future<List<Map<String, String>>> _loadSubfolders(
      String collection, String rubriqueId) async {
    final qs = await _db
        .collection('$collection/$rubriqueId/items')
        .where('type', isEqualTo: 'page')
        .where('deleted', isEqualTo: false)
        .where('archived', isEqualTo: false)
        .orderBy('createdAt', descending: true)
        .limit(500)
        .get();
    return qs.docs.map((d) {
      final m = d.data();
      return {'id': d.id, 'title': (m['title'] as String?) ?? 'Sans titre'};
    }).toList();
  }

  // --- Migration optionnelle : convertir anciennes notes inline -> note ---
  Future<void> fixMovedTaskNotes() async {
    final db = FirebaseFirestore.instance;

    for (int i = 1; i <= 10; i++) {
      final col = i.toString();

      final rubs = await db
          .collection(col)
          .where('deleted', isEqualTo: false)
          .get();

      for (final r in rubs.docs) {
        final items = await db
            .collection('$col/${r.id}/items')
            .where('type', isEqualTo: 'inline')
            .where('fromCollection', isEqualTo: 'tasks')
            .get();

        for (final it in items.docs) {
          await it.reference.update({
            'type': 'note',
            'backgroundColor': 0xFFFFFFFF,
            'textColor': 0xFF111111,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
      }
    }
  }

  // ---------------------------
  //  UI
  // ---------------------------
  @override
  Widget build(BuildContext context) {
    final bgTop = pageColor.withOpacity(0.14);
    final bgBottom = pageColor.withOpacity(0.06);

    return Scaffold(
      appBar: NAAppBar(
        title: _titleLabel,
        backgroundColor: pageColor,
        foregroundColor: textOnColor,
        onColorTap: _openColorCustomization,
        actions: [
          if (kDebugMode)
            IconButton(
              tooltip: 'Migration inline → note',
              icon: const Icon(Icons.build),
              onPressed: () async {
                await fixMovedTaskNotes();
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Migration terminée.')),
                );
              },
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: pageColor,
        onPressed: _openAssistant,
        child: Icon(Icons.add, color: textOnColor),
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [bgTop, bgBottom],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: StreamBuilder<QuerySnapshot>(
          stream: _db
              .collection('tasks')
              .orderBy('updatedAt', descending: true)
              .snapshots(),
          builder: (_, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: Text(
                  'Erreur : ${snapshot.error}',
                  style: const TextStyle(color: Colors.red),
                ),
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }

            final docs = snapshot.data!.docs.where((d) {
              final m = (d.data() ?? {}) as Map<String, dynamic>;
              final deleted = (m['deleted'] ?? false) == true;
              final archived = (m['archived'] ?? false) == true;
              return !deleted && !archived;
            }).toList();

            if (docs.isEmpty) {
              return Center(
                child: Text(
                  'Aucune tâche',
                  style: TextStyle(color: textOnColor.withOpacity(0.85)),
                ),
              );
            }

            return ListView.builder(
              itemCount: docs.length,
              itemBuilder: (_, i) {
                final d = docs[i];
                final m = (d.data() ?? {}) as Map<String, dynamic>;

                final title = (m['title'] ?? m['titre'] ?? '').toString().trim();
                final content = (m['content'] ??
                        m['texte'] ??
                        m['text'] ??
                        m['body'] ??
                        '')
                    .toString();

                final createdAt = m['createdAt'];
                String created = '';
                if (createdAt is Timestamp) {
                  created =
                      DateFormat('dd/MM/yyyy HH:mm').format(createdAt.toDate());
                }

                return Card(
                  color: Colors.white,
                  margin:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: ListTile(
                    title: Text(
                      title.isEmpty ? 'Sans titre' : title,
                      style: const TextStyle(
                          color: Colors.black, fontWeight: FontWeight.w600),
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 6.0),
                      child: Text(
                        [
                          if (created.isNotEmpty) 'Créée le $created',
                          content,
                        ].where((s) => s.trim().isNotEmpty).join('\n\n'),
                        maxLines: 8,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.black87),
                      ),
                    ),
                    isThreeLine: true,
                    trailing: Wrap(
                      children: [
                        IconButton(
                          tooltip: 'Déplacer',
                          icon: const Icon(Icons.drive_file_move_outlined),
                          onPressed: () => _move(d.id),
                        ),
                        IconButton(
                          tooltip: 'Archiver',
                          icon: const Icon(Icons.archive),
                          onPressed: () async {
                            await _archive(d.id);
                            if (!mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Note archivée.')),
                            );
                          },
                        ),
                        IconButton(
                          tooltip: 'Supprimer',
                          icon: const Icon(Icons.delete),
                          onPressed: () async {
                            await _trash(d.id);
                            if (!mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Note envoyée à la corbeille.')),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
