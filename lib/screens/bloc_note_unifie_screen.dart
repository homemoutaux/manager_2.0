// lib/screens/bloc_note_unifie_screen.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/na_app_bar.dart';
import 'colors_customization_screen.dart';
import 'archive_send_mail_extension.dart';
import '../services/firestore_service.dart';

/// Écran unifié : UI identique aux archives + éditeur en haut.
class BlocNoteUnifieScreen extends StatefulWidget {
  const BlocNoteUnifieScreen({super.key});

  @override
  State<BlocNoteUnifieScreen> createState() => _BlocNoteUnifieScreenState();
}

class _BlocNoteUnifieScreenState extends State<BlocNoteUnifieScreen> {
  final TextEditingController _controller = TextEditingController();
  bool _saving = false;

  Color pageColor = Colors.pinkAccent;
  Color get textOnColor =>
      ThemeData.estimateBrightnessForColor(pageColor) == Brightness.dark
          ? Colors.white
          : Colors.black;

  final Map<String, String> _defaultCollectionLabels = const {
    'archives': 'Archives',
    '1': 'Page 1','2': 'Page 2','3': 'Page 3','4': 'Page 4','5': 'Page 5',
    '6': 'Page 6','7': 'Page 7','8': 'Page 8','9': 'Page 9','10': 'Page 10',
  };
  Map<String, String> _collectionLabels = {};

  @override
  void initState() {
    super.initState();
    _loadColor();
    _loadCollectionLabels();
  }

  Future<void> _loadColor() async {
    final prefs = await SharedPreferences.getInstance();
    final argb = prefs.getInt('color_bloc_note_archives') ?? Colors.pinkAccent.value;
    setState(() => pageColor = Color(argb));
  }

  Future<void> _loadCollectionLabels() async {
    final prefs = await SharedPreferences.getInstance();
    final labels = <String, String>{}..addAll(_defaultCollectionLabels);
    for (final key in _defaultCollectionLabels.keys) {
      final v = prefs.getString('label_$key');
      if (v != null && v.trim().isNotEmpty) labels[key] = v.trim();
    }
    setState(() => _collectionLabels = labels);
  }

  Future<void> _openColorCustomization() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ColorsCustomizationScreen(
          focusKey: 'bloc_note_archives',
          currentColor: pageColor,
        ),
      ),
    );
    await _loadColor();
  }

  // ===== Enregistrer une note dans bloc_note_archives =====
  Future<void> _saveNote() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final content = _controller.text.trim();
    if (content.isEmpty) return;

    setState(() => _saving = true);
    try {
      final firstLine = content.split('\n').first.trim();
      final title = firstLine.isEmpty
          ? 'Sans titre'
          : (firstLine.length > 80 ? '${firstLine.substring(0, 80)}…' : firstLine);

      await FirebaseFirestore.instance.collection('bloc_note_archives').add({
        'userId': user.uid,
        'title': title,
        'content': content,
        'archivedAt': Timestamp.now(),
      });

      _controller.clear();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Note enregistrée.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur lors de l’enregistrement: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ===== Corbeille (service + fallback fiable) =====
  Future<void> _moveToTrash(DocumentSnapshot doc) async {
    try {
      await FirestoreService().moveArchiveEntryToTrash(doc.id);
      // si le doc existe encore ou n'a pas 'deleted':true, fallback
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
      'originalId': doc.id,
      'title': (data['title'] ?? '').toString(),
      'content': (data['content'] ?? '').toString(),
      'archivedAt': data['archivedAt'],
      'deletedAt': Timestamp.now(),
      'type': 'archive_note',
      'deleted': true,
    };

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

  // ===== Déplacement vers 1..10 (rubriques propres) =====
  Future<List<Map<String, String>>> _loadRubriques(String collectionName) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final col = FirebaseFirestore.instance.collection(collectionName);

    // stricte : rubriques marquées
    Future<List<Map<String, String>>> strictQuery() async {
      try {
        Query q = col
            .where('deleted', isEqualTo: false)
            .where('archived', isEqualTo: false)
            .where(Filter.or(
              Filter('type', isEqualTo: 'rubrique'),
              Filter('rubrique', isEqualTo: true),
            ));
        if (uid != null) q = q.where('userId', isEqualTo: uid);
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

    // fallback : filtre côté client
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

    // sonde items pour écarter les pages résiduelles (utile surtout “1”)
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

  Future<void> _moveArchiveToRubrique({
    required DocumentSnapshot doc,
    required String destCollection,
    required String? rubriqueId,
    String? newRubriqueTitle,
  }) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final data = doc.data() as Map<String, dynamic>;
    final content = (data['content'] ?? '').toString();
    final archivedAt = (data['archivedAt'] as Timestamp?)?.toDate();
    String destRubriqueId = (rubriqueId ?? '').trim();

    if (destRubriqueId.isEmpty) {
      final folderTitle = (newRubriqueTitle ?? '').trim().isEmpty
          ? 'Dossier ${DateFormat('dd/MM HH:mm').format(DateTime.now())}'
          : newRubriqueTitle!.trim();

      final ref = await FirebaseFirestore.instance.collection(destCollection).add({
        'title': folderTitle,
        'deleted': false,
        'archived': false,
        'createdAt': Timestamp.now(),
        'type': 'rubrique',
        'rubrique': true,
        if (uid != null) 'userId': uid,
      });
      destRubriqueId = ref.id;
    }

    final firstLine = content.split('\n').first.trim();
    final title = firstLine.isEmpty
        ? _bestTitleFromContent(content, archivedAt)
        : (firstLine.length > 60 ? '${firstLine.substring(0, 60)}…' : firstLine);

    await FirebaseFirestore.instance
        .collection('$destCollection/$destRubriqueId/items')
        .add({
      'title': title,
      'content': content,
      'type': 'page',
      'deleted': false,
      'archived': false,
      'createdAt': Timestamp.now(),
      'archivedFromBlocNote': true,
      if (archivedAt != null) 'archivedAtOriginal': Timestamp.fromDate(archivedAt),
      if (uid != null) 'userId': uid,
    });

    await doc.reference.delete();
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

  void _openMoveDialogForArchive(DocumentSnapshot doc) async {
    // on charge les pages “1..10” avec labels depuis le service
    final pages = await FirestoreService().fixedPages1to10WithLabels();
    if (!mounted) return;

    if (pages.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Aucune page 1–10 trouvée.')),
      );
      return;
    }

    String? selectedCollection; // "1"… "10"
    String selectedRubriqueId = '';
    String? newRubriqueTitle;
    List<Map<String, String>> rubriques = [];

    // boîte de dialogue
    // ignore: use_build_context_synchronously
    showDialog<void>(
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
            title: const Text('Déplacer vers…'),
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
                            doc: doc,
                            destCollection: selectedCollection!,
                            rubriqueId: selectedRubriqueId.isEmpty ? null : selectedRubriqueId,
                            newRubriqueTitle: newRubriqueTitle,
                          );
                          if (!mounted) return;
                          Navigator.pop(context);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Note déplacée.')),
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

  @override
  Widget build(BuildContext context) {
    final bgTop = pageColor.withOpacity(0.16);
    final bgBottom = pageColor.withOpacity(0.08);

    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      appBar: NAAppBar(
        title: 'Archives du Bloc-note',
        backgroundColor: pageColor,
        foregroundColor: textOnColor,
        onColorTap: _openColorCustomization,
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [bgTop, bgBottom],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: Column(
          children: [
            // === ÉDITEUR (haut) ===
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _controller,
                    minLines: 3,
                    maxLines: 6,
                    decoration: const InputDecoration(
                      labelText: 'Votre note',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: ElevatedButton.icon(
                      icon: _saving
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.archive_outlined),
                      label: const Text('Enregistrer'),
                      onPressed: _saving ? null : _saveNote,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: pageColor,
                        foregroundColor: textOnColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            // === LISTE ARCHIVES (bas) ===
            Expanded(
              child: user == null
                  ? const Center(child: Text('Utilisateur non connecté.'))
                  : StreamBuilder<QuerySnapshot>(
                      stream: FirebaseFirestore.instance
                          .collection('bloc_note_archives')
                          .where('userId', isEqualTo: user.uid)
                          .snapshots(),
                      builder: (context, snapshot) {
                        if (snapshot.connectionState == ConnectionState.waiting) {
                          return const Center(child: CircularProgressIndicator());
                        }
                        if (snapshot.hasError) {
                          return Center(child: Text('Erreur: ${snapshot.error}'));
                        }
                        final raw = snapshot.data?.docs ?? const [];
                        final docs = [...raw]..sort((a, b) {
                          final ta = (a['archivedAt'] as Timestamp?)?.toDate();
                          final tb = (b['archivedAt'] as Timestamp?)?.toDate();
                          if (ta == null && tb == null) return 0;
                          if (ta == null) return 1;
                          if (tb == null) return -1;
                          return tb.compareTo(ta);
                        });

                        if (docs.isEmpty) {
                          return Center(
                            child: Text(
                              'Aucune note archivée',
                              style: TextStyle(color: textOnColor.withOpacity(0.85)),
                            ),
                          );
                        }

                        return ListView.builder(
                          itemCount: docs.length,
                          itemBuilder: (context, index) {
                            final doc = docs[index];
                            final data = doc.data() as Map<String, dynamic>;
                            final content = (data['content'] ?? '') as String;
                            final ts = data['archivedAt'];
                            final archivedAt = ts is Timestamp ? ts.toDate() : null;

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
                                      tooltip: 'Déplacer vers…',
                                      onPressed: () => _openMoveDialogForArchive(doc),
                                    ),
                                    PopupMenuButton<String>(
                                      tooltip: 'Plus',
                                      itemBuilder: (_) => const [
                                        PopupMenuItem(value: 'send_mail', child: Text('Envoyer par mail')),
                                      ],
                                      onSelected: (v) async {
                                        if (v == 'send_mail') {
                                          await showDialog<void>(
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
                                      icon: const Icon(Icons.visibility),
                                      tooltip: 'Voir / Copier',
                                      onPressed: () {
                                        showDialog<void>(
                                          context: context,
                                          builder: (_) => AlertDialog(
                                            title: const Text('Contenu de l’archive'),
                                            content: SelectableText(content),
                                            actions: [
                                              TextButton(
                                                onPressed: () => Navigator.pop(context),
                                                child: const Text('Fermer'),
                                              ),
                                            ],
                                          ),
                                        );
                                      },
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline),
                                      tooltip: 'Mettre à la corbeille',
                                      onPressed: () async {
                                        final confirm = await showDialog<bool>(
                                          context: context,
                                          builder: (_) => AlertDialog(
                                            title: const Text('Envoyer cette note à la corbeille ?'),
                                            content: const Text('Vous pourrez la restaurer depuis la Corbeille.'),
                                            actions: [
                                              TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Annuler')),
                                              ElevatedButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Envoyer')),
                                            ],
                                          ),
                                        );
                                        if (confirm == true) await _moveToTrash(doc);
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
          ],
        ),
      ),
    );
  }
}
