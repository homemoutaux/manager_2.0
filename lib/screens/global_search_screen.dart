import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

// Auth & sécurité
import '../services/biometric_helper.dart';
import '../services/security_settings_service.dart';

// Pages
import 'generic_doc_viewer_screen.dart';
import 'rubriques_list_page.dart';
import 'rubrique_items_list_page.dart';
import '../services/firestore_service.dart';

class GlobalSearchScreen extends StatefulWidget {
  const GlobalSearchScreen({super.key});

  @override
  State<GlobalSearchScreen> createState() => _GlobalSearchScreenState();
}

class _GlobalSearchScreenState extends State<GlobalSearchScreen> {
  final _qCtrl = TextEditingController();
  final _focus = FocusNode();

  bool _searching = false;
  List<_Hit> _hits = [];

  // ✅ Auth mémorisée collection par collection dans cette session
  final Map<String, bool> _authOk = {};

  // Collections à parcourir (adapter si besoin)
  final List<String> _collections = const [
    '1',
    '2',
    '3',
    '6',
    '4',
    '7',
    '5',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  void dispose() {
    _qCtrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  // ---------- AUTH ----------
  /// Nouveau comportement :
  /// - si méthode = 'biometric'  -> demander uniquement la biométrie (pas de PIN)
  /// - si méthode = 'pin'        -> demander uniquement le PIN
  /// - sinon (non défini)        -> biométrie puis PIN en fallback
  Future<bool> _ensureAuthFor(String collection) async {
    try {
      final needs = await SecuritySettingsService.requiresAuthentication(collection);
      if (!needs) return true;
      if (_authOk[collection] == true) return true;

      final method = await SecuritySettingsService.getAuthMethod(collection);

      bool ok = false;
      if (method == 'biometric') {
        ok = await BiometricHelper.authenticate(
          context: context,
          key: collection,
          method: 'biometric',
        );
        if (!ok) {
          // pas de fallback PIN quand la biométrie est explicitement sélectionnée
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Authentification biométrique requise.')),
          );
        }
      } else if (method == 'pin') {
        ok = await BiometricHelper.authenticate(
          context: context,
          key: collection,
          method: 'pin',
        );
      } else {
        // Méthode non définie : comportement legacy
        ok = await BiometricHelper.authenticate(context: context, key: collection);
        if (!ok) {
          ok = await BiometricHelper.authenticate(
            context: context,
            key: collection,
            method: 'pin',
          );
        }
      }

      _authOk[collection] = ok;
      return ok;
    } catch (_) {
      return false;
    }
  }

  // ---------- RECHERCHE ----------
  Future<void> _performSearch(String query) async {
    final q = query.trim();
    if (q.length < 2) {
      setState(() => _hits = []);
      return;
    }

    setState(() => _searching = true);
    final List<_Hit> results = [];

    for (final coll in _collections) {
      final ok = await _ensureAuthFor(coll);
      if (!ok) continue;

      try {
        // 1) Parcourt des rubriques (top-level)
        final rubriquesSnap = await FirebaseFirestore.instance
            .collection(coll)
            .where('deleted', isEqualTo: false)
            .where('archived', isEqualTo: false)
            .orderBy('createdAt', descending: false)
            .get();

        for (final r in rubriquesSnap.docs) {
          final data = (r.data()..removeWhere((k, v) => v == null));
          final title = _bestTitle(data, fallback: r.id);
          final joined = _joinTextFields(data);

          if (_contains(joined, q)) {
            results.add(_Hit(
              collection: coll,
              isItem: false,
              rubriqueId: r.id,
              docId: r.id,
              title: title,
              snippet: _snippet(joined, q),
            ));
          }

          // 2) Items de la rubrique (sous-collection "items")
          try {
            final itemsSnap = await r.reference
                .collection('items')
                .where('deleted', isEqualTo: false)
                .where('archived', isEqualTo: false)
                .orderBy('createdAt', descending: false)
                .get();

            for (final it in itemsSnap.docs) {
              final d = (it.data()..removeWhere((k, v) => v == null));
              final t = _bestTitle(d, fallback: it.id);
              final j = _joinTextFields(d);
              if (_contains(j, q)) {
                results.add(_Hit(
                  collection: coll,
                  isItem: true,
                  rubriqueId: r.id,
                  docId: it.id,
                  title: t,
                  snippet: _snippet(j, q),
                ));
              }
            }
          } catch (_) {
            // ignore
          }
        }
      } catch (_) {
        // ignore
      }
    }

    if (!mounted) return;
    setState(() {
      _hits = results;
      _searching = false;
    });
  }

  // Helpers texte
  String _bestTitle(Map<String, dynamic> data, {required String fallback}) {
    for (final k in const ['title','label','name','site','compte','intitule']) {
      final v = data[k];
      if (v is String && v.trim().isNotEmpty) return v.trim();
    }
    return fallback;
  }

  String _joinTextFields(Map<String, dynamic> data) {
    final buf = StringBuffer();
    data.forEach((k, v) {
      if (v is String && v.trim().isNotEmpty) {
        buf.write(v);
        buf.write(' ');
      }
    });
    return buf.toString();
  }

  bool _contains(String haystack, String needle) =>
      haystack.toLowerCase().contains(needle.toLowerCase());

  String _snippet(String haystack, String needle) {
    final h = haystack;
    final n = needle.toLowerCase();
    final idx = h.toLowerCase().indexOf(n);
    if (idx < 0) return h.length > 160 ? '${h.substring(0, 160)}…' : h;

    final start = (idx - 40).clamp(0, h.length);
    final end = (idx + n.length + 40).clamp(0, h.length);
    final pre = start > 0 ? '…' : '';
    final post = end < h.length ? '…' : '';
    return '$pre${h.substring(start, end)}$post';
  }

  IconData _iconForCollection(String coll) {
    switch (coll) {
      case '1': return Icons.note_alt_rounded;
      case '2': return Icons.lock_rounded;
      case '3': return Icons.shopping_basket_rounded;
      case '6': return Icons.badge_rounded;
      case '4': return Icons.travel_explore_rounded;
      case '7': return Icons.family_restroom_rounded;
      case '5': return Icons.work_rounded;
      default: return Icons.folder_rounded;
    }
  }

  Color _colorForCollection(String coll) {
    switch (coll) {
      case '1':
      case '2':
      case '3': return Colors.orange;
      case '6': return Colors.blue;
      case '4': return Colors.teal;
      case '7': return Colors.purple;
      case '5': return Colors.brown;
      default: return Colors.grey;
    }
  }

  void _openClasseur(String collection) {
    final (label, color) = _metaFor(collection);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RubriquesListPage(
          collectionName: collection,
          title: label,
          baseColor: color,
        ),
      ),
    );
  }

  (String, Color) _metaFor(String coll) {
    switch (coll) {
      case '1': return ('1', Colors.orange);
      case '2': return ('2', Colors.orange);
      case '3': return ('3', Colors.green);
      case '6': return ('6', Colors.blue);
      case '4': return ('4', Colors.teal);
      case '7': return ('7', Colors.purple);
      case '5': return ('5', Colors.brown);
      default: return (coll, Colors.grey);
    }
  }

  // ---------- UI ----------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Recherche')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: TextField(
              controller: _qCtrl,
              focusNode: _focus,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'Rechercher (au moins 2 caractères)…',
                border: const OutlineInputBorder(),
                suffixIcon: _qCtrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _qCtrl.clear();
                          setState(() => _hits = []);
                          _focus.requestFocus();
                        },
                      )
                    : null,
              ),
              onChanged: (s) {
                if (s.trim().length >= 2) {
                  _performSearch(s);
                } else {
                  setState(() => _hits = []);
                }
              },
              onSubmitted: _performSearch,
            ),
          ),
          if (_searching) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: _hits.isEmpty
                ? const _Empty()
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
                    itemCount: _hits.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final h = _hits[i];
                      final icon = _iconForCollection(h.collection);
                      final col = _colorForCollection(h.collection);
                      final subtitle = null;
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: col.withOpacity(0.15),
                          child: Icon(icon, color: col),
                        ),
                        title: Text(h.title),
                        subtitle: FutureBuilder<String>(
                            future: FirestoreService().getLabel(h.collection, h.collection),
                            builder: (context, snap) {
                              final loc = snap.data ?? h.collection;
                              final right = h.isItem ? 'item' : 'rubrique';
                              final line = '$loc • $right';
                              if (h.snippet == null) return Text(line);
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(line),
                                  const SizedBox(height: 4),
                                  Text(
                                    h.snippet!,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12, color: Colors.black54),
                                  ),
                                ],
                              );
                            },
                          ),
                        onTap: () async {
                          final ok = await _ensureAuthFor(h.collection);
                          if (!ok) return;

                          final collectionPath = h.isItem
                              ? '${h.collection}/${h.rubriqueId}/items'
                              : h.collection;

                          final doc = await FirebaseFirestore.instance
                              .collection(h.collection)
                              .doc(h.rubriqueId)
                              .get();
                          final rubriqueTitle = (doc.data()?['title'] as String?) ?? 'Sans titre';
                          final color = _colorForCollection(h.collection);
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => RubriqueItemsListPage(
                                parentCollection: h.collection,
                                rubriqueId: h.rubriqueId,
                                rubriqueTitle: rubriqueTitle,
                                baseColor: color,
                                preAuthenticated: true,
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

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24.0),
        child: Text(
          'Tape au moins 2 caractères pour lancer la recherche.',
          style: TextStyle(color: Colors.black54),
        ),
      ),
    );
  }
}

class _Hit {
  final String collection;
  final bool isItem;
  final String rubriqueId; // égal au docId pour une rubrique
  final String docId;
  final String title;
  final String? snippet;

  _Hit({
    required this.collection,
    required this.isItem,
    required this.rubriqueId,
    required this.docId,
    required this.title,
    required this.snippet,
  });
}
