// lib/screens/bloc_note_archives_screen.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/na_app_bar.dart';
import 'colors_customization_screen.dart';
import 'archive_send_mail_extension.dart';
import '../services/firestore_service.dart';

class BlocNoteArchivesScreen extends StatefulWidget {
  const BlocNoteArchivesScreen({Key? key}) : super(key: key);

  @override
  State<BlocNoteArchivesScreen> createState() => _BlocNoteArchivesScreenState();
}

class _BlocNoteArchivesScreenState extends State<BlocNoteArchivesScreen> {
  Color pageColor = const Color(0xFFB3E5FC);
  Color textOnColor = Colors.white;

  @override
  void initState() {
    super.initState();
    _loadCustomColors();
  }

  Future<void> _loadCustomColors() async {
    final prefs = await SharedPreferences.getInstance();
    final sBg = prefs.getString('color_bloc_note_archives');
    final sTx = prefs.getString('textcolor_bloc_note_archives');
    setState(() {
      if (sBg != null) { try { pageColor = Color(int.parse(sBg)); } catch (_) {} }
      if (sTx != null) { try { textOnColor = Color(int.parse(sTx)); } catch (_) {} }
    });
  }

  Future<void> _openColorCustomization() async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ColorsCustomizationScreen(
          focusKey: 'bloc_note_archives',
          currentColor: pageColor,
        ),
      ),
    );
    if (changed == true) await _loadCustomColors();
  }

  // ===== Corbeille : utilise le service si dispo, sinon fallback =====
  Future<void> _moveArchiveToTrash(DocumentSnapshot doc) async {
    try {
      // 1) Essaye ton service d’origine (une seule string attendu)
      await FirestoreService().moveArchiveEntryToTrash(doc.id);

      // 2) Si le doc est encore là / pas marqué supprimé, passe en fallback
      final after = await doc.reference.get();
      final exists = after.exists;
      final deletedFlag = (after.data() as Map<String, dynamic>?)?['deleted'] as bool? ?? false;
      if (exists && !deletedFlag) {
        await _fallbackCopyToTrashAndDelete(doc);
      }
    } catch (_) {
      await _fallbackCopyToTrashAndDelete(doc);
    }
  }

  Future<void> _fallbackCopyToTrashAndDelete(DocumentSnapshot doc) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    final data = (doc.data() as Map<String, dynamic>? ?? {});
    final payload = {
      'userId': uid,
      'source': 'bloc_note_archives',
      'from': 'bloc_note_archives',
      'fromLabel': 'Archives du Bloc-notes',
      'sourceId': doc.id,
      'originalId': doc.id,
      'title': (data['title'] ?? '').toString(),
      'content': (data['content'] ?? '').toString(),
      'archivedAt': data['archivedAt'],
      'deletedAt': Timestamp.now(),
      'type': 'archive_note',
      'deleted': true,
    };

    // évite les doublons si déjà envoyée
    final exists = await FirebaseFirestore.instance
        .collection('trash')
        .where('userId', isEqualTo: uid)
        .where('source', isEqualTo: 'bloc_note_archives')
        .where('originalId', isEqualTo: doc.id)
        .limit(1)
        .get();
    if (exists.docs.isEmpty) {
      await FirebaseFirestore.instance.collection('trash').add(payload);
    }

    await doc.reference.delete();
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      return const Scaffold(body: Center(child: Text("Utilisateur non connecté.")));
    }

    final query = FirebaseFirestore.instance
        .collection('bloc_note_archives')
        .where('userId', isEqualTo: user.uid);

    final bgTop = pageColor.withOpacity(0.16);
    final bgBottom = pageColor.withOpacity(0.08);

    return Scaffold(
      appBar: NAAppBar(
        title: "Archives du Bloc-notes",
        backgroundColor: pageColor,
        foregroundColor: textOnColor,
        onColorTap: _openColorCustomization,
        forceBack: true,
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
          stream: query.snapshots(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(child: Text("Erreur de chargement.", style: TextStyle(color: textOnColor)));
            }
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            final docsRaw = snapshot.data!.docs;
            if (docsRaw.isEmpty) {
              return Center(child: Text("Aucune archive pour l’instant.", style: TextStyle(color: textOnColor)));
            }

            final docs = [...docsRaw]..sort((a, b) {
              final ta = (a['archivedAt'] as Timestamp?)?.toDate();
              final tb = (b['archivedAt'] as Timestamp?)?.toDate();
              if (ta == null && tb == null) return 0;
              if (ta == null) return 1;
              if (tb == null) return -1;
              return tb.compareTo(ta);
            });

            return ListView.builder(
              itemCount: docs.length,
              itemBuilder: (context, index) {
                final doc = docs[index];
                final content = (doc['content'] ?? '') as String;
                final ts = (doc['archivedAt'] as Timestamp?);
                final archivedAt = ts?.toDate();

                return Card(
                  margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  child: ListTile(
                    title: Text(
                      content.length > 120 ? '${content.substring(0, 120)}...' : content,
                      style: const TextStyle(fontSize: 16),
                    ),
                    subtitle: archivedAt == null
                        ? const Text('Date inconnue')
                        : Text('Archivé le ${DateFormat('dd/MM/yyyy HH:mm').format(archivedAt)}'),
                    isThreeLine: true,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.drive_file_move),
                          tooltip: "Déplacer vers…",
                          onPressed: () => _openMoveDialogForArchive(doc),
                        ),
                        PopupMenuButton<String>(
                          tooltip: 'Plus',
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'send_mail', child: Text('Envoyer par mail')),
                          ],
                          onSelected: (v) async {
                            if (v == 'send_mail') {
                              await showDialog(
                                context: context,
                                builder: (_) => ArchiveSendMailDialog(
                                  title: 'Note archivée',
                                  content: content,
                                ),
                              );
                            }
                          },
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline),
                          tooltip: "Envoyer à la corbeille",
                          onPressed: () async {
                            final confirm = await showDialog<bool>(
                              context: context,
                              builder: (_) => AlertDialog(
                                title: const Text("Envoyer cette note à la corbeille ?"),
                                content: const Text("Vous pourrez la restaurer depuis la Corbeille."),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.of(context).pop(false),
                                    child: const Text("Annuler"),
                                  ),
                                  ElevatedButton(
                                    onPressed: () => Navigator.of(context).pop(true),
                                    child: const Text("Envoyer"),
                                  ),
                                ],
                              ),
                            );
                            if (confirm == true) {
                              try {
                                await _moveArchiveToTrash(doc);
                                if (!mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Note envoyée à la corbeille.')),
                                );
                              } catch (e) {
                                if (!mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('Erreur corbeille: $e')),
                                );
                              }
                            }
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

  Future<void> _openMoveDialogForArchive(QueryDocumentSnapshot doc) async {
    final data = doc.data() as Map<String, dynamic>;
    final String content = (data['content'] ?? '') as String;
    final Timestamp? ts = data['archivedAt'] as Timestamp?;
    final DateTime? archivedAt = ts?.toDate();

    // Charge 1..10 via service (avec labels)
    final pages = await FirestoreService().fixedPages1to10WithLabels();
    if (pages.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Aucune page 1–10 trouvée.')),
      );
      return;
    }

    String? selectedCollection; // "1"… "10"
    String selectedRubriqueId = '';
    String? newRubriqueTitle;
    List<Map<String, String>> rubriques = [];

    await showDialog(
      context: context,
      builder: (_) {
        return StatefulBuilder(builder: (context, setStateDialog) {
          Future<void> _onSelectCollection(String? coll) async {
            setStateDialog(() {
              selectedCollection = coll;
              selectedRubriqueId = '';
              rubriques = [];
            });
            if (coll != null) {
              rubriques = await _loadRubriques(coll);
              setStateDialog(() {});
            }
          }

          return AlertDialog(
            title: const Text('Déplacer la note'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Page (1–10)',
                      border: OutlineInputBorder(),
                    ),
                    value: selectedCollection,
                    items: pages
                        .map((p) => DropdownMenuItem(
                              value: p['id'],
                              child: Text(p['label'] ?? p['id']!),
                            ))
                        .toList(),
                    onChanged: _onSelectCollection,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Dossier',
                      border: OutlineInputBorder(),
                    ),
                    value: selectedRubriqueId.isEmpty ? '' : selectedRubriqueId,
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('— Aucun (créer un dossier) —'),
                      ),
                      ...rubriques.map((r) => DropdownMenuItem(
                            value: r['id'],
                            child: Text(r['title']!),
                          )),
                    ],
                    onChanged: (v) => setStateDialog(() => selectedRubriqueId = v ?? ''),
                  ),
                  const SizedBox(height: 12),
                  if (selectedRubriqueId.isEmpty)
                    TextField(
                      decoration: const InputDecoration(
                        labelText: 'Titre du nouveau dossier',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (v) => newRubriqueTitle = v.trim(),
                    ),
                  const SizedBox(height: 16),
                  if (archivedAt != null)
                    Row(
                      children: [
                        const Icon(Icons.schedule, size: 18),
                        const SizedBox(width: 8),
                        Text('Note archivée le ${DateFormat('dd/MM/yyyy HH:mm').format(archivedAt)}'),
                      ],
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Annuler'),
              ),
              ElevatedButton.icon(
                icon: const Icon(Icons.drive_file_move),
                label: const Text('Déplacer'),
                onPressed: (selectedCollection == null)
                    ? null
                    : () async {
                        try {
                          await _moveArchiveToRubrique(
                            archiveDoc: doc,
                            targetCollection: selectedCollection!,
                            targetRubriqueId: selectedRubriqueId.isEmpty ? null : selectedRubriqueId,
                            newRubriqueTitle: newRubriqueTitle,
                          );
                          if (!mounted) return;
                          Navigator.pop(context);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Note déplacée avec succès.')),
                          );
                        } catch (e) {
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Erreur: $e')),
                          );
                        }
                      },
              ),
            ],
          );
        });
      },
    );
  }

  /// Liste de rubriques "propres" pour une page donnée.
  Future<List<Map<String, String>>> _loadRubriques(String collectionName) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final col = FirebaseFirestore.instance.collection(collectionName);

    // 1) Requête stricte : uniquement des rubriques marquées
    Future<List<Map<String, String>>> strictQuery() async {
      try {
        Query q = col
            .where('deleted', isEqualTo: false)
            .where('archived', isEqualTo: false)
            .where(Filter.or(
              Filter('type', isEqualTo: 'rubrique'),
              Filter('rubrique', isEqualTo: true),
            ));
        if (uid != null) {
          q = q.where('userId', isEqualTo: uid);
        }
        final snap = await q.get();
        final items = snap.docs.map((d) {
          final m = d.data() as Map<String, dynamic>;
          final title = (m['title'] as String?)?.trim();
          return {
            'id': d.id,
            'title': (title == null || title.isEmpty) ? 'Sans titre' : title,
            '_createdAt': (m['createdAt'] is Timestamp)
                ? (m['createdAt'] as Timestamp).toDate().toIso8601String()
                : '',
          };
        }).toList();
        items.sort((a, b) => (a['_createdAt'] ?? '').compareTo(b['_createdAt'] ?? ''));
        return items.map((e) => {'id': e['id']!, 'title': e['title']!}).toList();
      } catch (_) {
        return <Map<String, String>>[];
      }
    }

    // 2) Fallback : filtre côté client pour écarter les pages (content présent)
    Future<List<Map<String, String>>> clientFilter() async {
      try {
        final snap = await col.get();
        final out = <Map<String, String>>[];
        for (final d in snap.docs) {
          final m = d.data() as Map<String, dynamic>;
          final deleted = (m['deleted'] as bool?) ?? false;
          final archived = (m['archived'] as bool?) ?? false;
          if (deleted || archived) continue;

          final hasContent = (m['content'] != null) && m['content'].toString().trim().isNotEmpty;
          final type = (m['type'] ?? '').toString().trim().toLowerCase();
          final isMarkedRubrique = type == 'rubrique' || (m['rubrique'] as bool?) == true;

          if (!isMarkedRubrique && hasContent) continue;
          if (m.containsKey('userId') && uid != null && m['userId'] != uid) continue;

          final title = (m['title'] as String?)?.trim() ?? '';
          out.add({
            'id': d.id,
            'title': title.isEmpty ? 'Sans titre' : title,
            '_createdAt': (m['createdAt'] is Timestamp)
                ? (m['createdAt'] as Timestamp).toDate().toIso8601String()
                : '',
          });
        }
        out.sort((a, b) => (a['_createdAt'] ?? '').compareTo(b['_createdAt'] ?? ''));
        return out.map((e) => {'id': e['id']!, 'title': e['title']!}).toList();
      } catch (_) {
        return const <Map<String, String>>[];
      }
    }

    // 3) Dernier filet : ne garder que les docs qui ont une sous-collection items non vide
    Future<List<Map<String, String>>> probeItemsSubcollection(
        List<Map<String, String>> candidates) async {
      final out = <Map<String, String>>[];
      for (final c in candidates) {
        try {
          final probe = await FirebaseFirestore.instance
              .collection('$collectionName/${c['id']}/items')
              .limit(1)
              .get();
          if (probe.docs.isNotEmpty) {
            out.add({'id': c['id']!, 'title': c['title']!});
          }
        } catch (_) {}
      }
      return out;
    }

    final s = await strictQuery();
    if (s.isNotEmpty) return s;

    final cf = await clientFilter();
    if (cf.isEmpty) return const <Map<String, String>>[];

    if (collectionName == '1') {
      final probed = await probeItemsSubcollection(cf);
      if (probed.isNotEmpty) return probed;
    }
    return cf;
  }

  /// Copie la note archivée dans la rubrique choisie (ou en crée une), puis supprime l’archive.
  Future<void> _moveArchiveToRubrique({
    required QueryDocumentSnapshot archiveDoc,
    required String targetCollection,
    String? targetRubriqueId,
    String? newRubriqueTitle,
  }) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final data = archiveDoc.data() as Map<String, dynamic>;
    final String content = (data['content'] ?? '') as String;
    final ts = data['archivedAt'] as Timestamp?;
    final DateTime now = DateTime.now();

    // 1) Crée le dossier si besoin
    String rubriqueId = (targetRubriqueId ?? '').trim();
    if (rubriqueId.isEmpty) {
      final String folderTitle =
          (newRubriqueTitle != null && newRubriqueTitle.trim().isNotEmpty)
              ? newRubriqueTitle.trim()
              : 'Dossier ${DateFormat('dd/MM HH:mm').format(now)}';

      final created = await FirebaseFirestore.instance
          .collection(targetCollection)
          .add({
        'title': folderTitle,
        'archived': false,
        'deleted': false,
        'createdAt': Timestamp.now(),
        'type': 'rubrique',
        'rubrique': true,
        if (uid != null) 'userId': uid,
      });
      rubriqueId = created.id;
    }

    // 2) Crée un item "page" avec la note
    final itemsCol =
        FirebaseFirestore.instance.collection('$targetCollection/$rubriqueId/items');

    final titleFromContent = _bestTitleFromContent(content, ts?.toDate());
    await itemsCol.add({
      'title': titleFromContent,
      'content': content,
      'type': 'page',
      'deleted': false,
      'archived': false,
      'createdAt': Timestamp.now(),
      'importedFrom': 'bloc_note_archives',
      'archivedAtOriginal': ts,
      'movedAt': Timestamp.now(),
      if (uid != null) 'userId': uid,
    });

    // 3) Supprime l’archive
    await archiveDoc.reference.delete();
  }

  String _bestTitleFromContent(String content, DateTime? archivedAt) {
    final firstLine = content.split('\n').first.trim();
    if (firstLine.isNotEmpty) {
      return firstLine.length > 60 ? '${firstLine.substring(0, 60)}…' : firstLine;
    }
    if (archivedAt != null) {
      return 'Bloc-note ${DateFormat('dd/MM HH:mm').format(archivedAt)}';
    }
    return 'Bloc-note';
  }
}
