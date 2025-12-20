import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';

// ⬇️ Ton module IA local (fourni par toi à la racine lib/)
import '../assistant_manager_module.dart' as ai;

/// Modèle interne pour une proposition/piste
class _Proposition {
  final String title;
  final String structured;
  final String legal;
  final List<String> tags;
  final int score;

  _Proposition({
    required this.title,
    required this.structured,
    required this.legal,
    required this.tags,
    required this.score,
  });

  Map<String, dynamic> toJson() => {
        'title': title,
        'structured': structured,
        'legal': legal,
        'tags': tags,
        'score': score,
      };

  static _Proposition fromMap(Map m) => _Proposition(
        title: (m['title'] ?? '').toString(),
        structured: (m['structured'] ?? '').toString(),
        legal: (m['legal'] ?? '').toString(),
        tags: (m['tags'] is List ? (m['tags'] as List).map((e) => e.toString()).toList() : <String>[]),
        score: int.tryParse((m['score'] ?? '0').toString()) ?? 0,
      );
}

/// Feuille de capture “Règlement / situation managériale”
/// - Utilise l’IA locale (assistant_manager_module.dart)
/// - Affiche des propositions (cartes) AVANT enregistrement
/// - Stocke le dossier en local (SharedPreferences) — aucune dépendance Firestore
class SituationCaptureSheet extends StatefulWidget {
  /// `origin` n’est plus utilisé pour filtrer Firestore, mais on le garde pour tracer l’origine (“home”, “1”…“10”).
  final String origin;
  final bool autoGenerate;
  final int topK;

  const SituationCaptureSheet({
    super.key,
    required this.origin,
    this.autoGenerate = true,
    this.topK = 3,
  });

  @override
  State<SituationCaptureSheet> createState() => _SituationCaptureSheetState();
}

class _SituationCaptureSheetState extends State<SituationCaptureSheet> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focus = FocusNode();

  Timer? _debounce;
  bool _loading = false;
  String _error = '';
  List<_Proposition> _propositions = [];
  _Proposition? _selected;

  @override
  void initState() {
    super.initState();
    if (widget.autoGenerate) {
      _controller.addListener(_onTextChanged);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    if (!widget.autoGenerate) return;
    final t = _controller.text.trim();
    _debounce?.cancel();
    if (t.isEmpty) {
      setState(() {
        _propositions = [];
        _selected = null;
        _error = '';
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 400), () => _search(t));
  }

  Future<void> _search(String query) async {
    setState(() {
      _loading = true;
      _error = '';
      _selected = null;
    });

    try {
      // 1) On tente d’utiliser TON IA locale
      final aiRes = await _queryLocalAI(query, widget.topK);
      if (aiRes.isNotEmpty) {
        setState(() {
          _propositions = aiRes;
          _loading = false;
        });
        return;
      }
      // 2) Fallback CSV (si jamais le module IA ne renvoie rien)
      final csvRes = await _queryCsvFallback(query, widget.topK);
      setState(() {
        _propositions = csvRes;
        _loading = false;
        if (_propositions.isEmpty) {
          _error = 'Aucune proposition trouvée pour cette saisie.';
        }
      });
    } catch (e) {
      setState(() {
        _loading = false;
        _error = 'Erreur de génération: $e';
      });
    }
  }

  /// Adapte dynamiquement les différentes signatures possibles du module IA local.
  /// On essaye dans cet ordre (exemples courants) :
  /// - ai.suggestSolutions(String text, {int topK})
  /// - ai.generateProposals(String text, {int topK})
  /// - ai.AssistantManager().propose(String text, {int topK})
  /// Chaque élément peut être Map ou objet; on extrait title/structured/legal/tags/score.
  Future<List<_Proposition>> _queryLocalAI(String text, int topK) async {
    dynamic res;
    try {
      // essai 1
      res = await ai.suggestSolutions(text, topK: topK);
    } catch (_) {
      try {
        // essai 2
        res = await ai.generateProposals(text, topK: topK);
      } catch (_) {
        try {
          // essai 3
          final manager = ai.AssistantManager();
          res = await manager.propose(text, topK: topK);
        } catch (_) {
          // pas d’API reconnue → none
          return [];
        }
      }
    }

    if (res is! List) return [];
    final out = <_Proposition>[];
    for (final e in res) {
      // Map ?
      if (e is Map) {
        out.add(_Proposition(
          title: (e['title'] ?? e['theme'] ?? e['label'] ?? '').toString(),
          structured: (e['structured'] ?? e['solution'] ?? e['reponse'] ?? '').toString(),
          legal: (e['legal'] ?? e['juridique'] ?? '').toString(),
          tags: (e['tags'] is List ? (e['tags'] as List).map((t) => t.toString()).toList() : <String>[]),
          score: int.tryParse((e['score'] ?? '0').toString()) ?? 0,
        ));
      } else {
        // Objet dynamique
        final m = <String, dynamic>{};
        try {
          // ignore: avoid_dynamic_calls
          m['title'] = (e.title ?? e.theme ?? e.label ?? '').toString();
          // ignore: avoid_dynamic_calls
          m['structured'] = (e.structured ?? e.solution ?? e.reponse ?? '').toString();
          // ignore: avoid_dynamic_calls
          m['legal'] = (e.legal ?? e.juridique ?? '').toString();
          // ignore: avoid_dynamic_calls
          m['tags'] = (e.tags is List ? (e.tags as List).map((t) => t.toString()).toList() : <String>[]);
          // ignore: avoid_dynamic_calls
          m['score'] = int.tryParse((e.score ?? '0').toString()) ?? 0;
        } catch (_) {}
        out.add(_Proposition.fromMap(m));
      }
    }
    // tri par score si dispo
    out.sort((a, b) => b.score.compareTo(a.score));
    return out.take(topK).toList();
  }

  /// Fallback CSV (assets/reglement.csv) – robuste, au cas où.
  Future<List<_Proposition>> _queryCsvFallback(String raw, int topK) async {
    List<_Proposition> list = [];
    try {
      final csv = await rootBundle.loadString('assets/reglement.csv');
      final lines = const LineSplitter().convert(csv).where((l) => l.trim().isNotEmpty).toList();
      if (lines.length < 2) return [];

      final headers = lines.first.split(';').map((s) => s.trim()).toList();
      int idxOf(List<String> aliases) {
        for (final a in aliases) {
          final i = headers.indexWhere((h) => h.toLowerCase() == a.toLowerCase());
          if (i != -1) return i;
        }
        return -1;
      }

      final idxTitle = idxOf(['theme', 'titre', 'title']);
      final idxStructured = idxOf(['reponse', 'solution', 'structured']);
      final idxLegal = idxOf(['juridique', 'legal']);
      final idxTags = idxOf(['tags', 'motscles', 'keywords']);

      int score(String text, String theme) {
        final r = text.toLowerCase();
        final t = theme.toLowerCase();
        if (t.isEmpty) return 0;
        int s = 0;
        for (final w in t.split(RegExp(r'\s+'))) {
          if (w.isEmpty) continue;
          if (r.contains(w)) s++;
        }
        if (r.contains(t)) s += 2;
        return s;
      }

      for (int i = 1; i < lines.length; i++) {
        final cols = lines[i].split(';');
        String col(int idx) => (idx >= 0 && idx < cols.length) ? cols[idx].trim() : '';
        final theme = col(idxTitle);
        if (theme.isEmpty) continue;
        final sc = score(raw, theme);
        if (sc <= 0) continue;

        list.add(_Proposition(
          title: theme,
          structured: col(idxStructured),
          legal: col(idxLegal),
          tags: (col(idxTags).isNotEmpty ? col(idxTags).split(',').map((e) => e.trim()).toList() : <String>[]),
          score: sc,
        ));
      }

      list.sort((a, b) => b.score.compareTo(a.score));
      return list.take(topK).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveLocally() async {
    final raw = _controller.text.trim();
    if (raw.isEmpty || _selected == null) return;

    final prefs = await SharedPreferences.getInstance();
    final String key = 'local_reglement_situations';

    final existing = prefs.getString(key);
    List<dynamic> arr = existing != null ? jsonDecode(existing) as List : <dynamic>[];

    final now = DateTime.now().toIso8601String();
    final doc = {
      'id': '${DateTime.now().millisecondsSinceEpoch}', // simple id
      'origin': widget.origin,
      'title': raw.split('\n').first,
      'input': raw,
      'summary': _selected!.title,
      'structured': _selected!.structured,
      'legal': _selected!.legal,
      'options': _propositions.map((p) => p.toJson()).toList(),
      'createdAt': now,
      'deleted': false,
    };

    arr.insert(0, doc);
    await prefs.setString(key, jsonEncode(arr));

    if (!mounted) return;
    Navigator.pop(context, doc); // on renvoie le doc créé
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.of(context).viewInsets;

    return Padding(
      padding: EdgeInsets.only(bottom: insets.bottom),
      child: SafeArea(
        child: Material(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40, height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade400,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Dictez/Écrivez votre situation',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 14.0, right: 8.0),
                      child: Icon(Icons.mic_none),
                    ),
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        focusNode: _focus,
                        minLines: 2,
                        maxLines: 6,
                        decoration: InputDecoration(
                          hintText: 'Ex.: Robert est encore arrivé en retard aujourd\'hui',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        textInputAction: TextInputAction.search,
                        onSubmitted: (v) {
                          if (!widget.autoGenerate) _search(v.trim());
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Rechercher',
                      onPressed: () => _search(_controller.text.trim()),
                      icon: const Icon(Icons.send),
                    ),
                  ],
                ),

                const SizedBox(height: 12),
                if (_loading) const LinearProgressIndicator(),
                if (!_loading && _error.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6.0),
                    child: Text(_error, style: const TextStyle(color: Colors.red)),
                  ),

                if (!_loading && _propositions.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      padding: EdgeInsets.zero,
                      itemCount: _propositions.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final p = _propositions[i];
                        final selected = _selected == p;
                        return InkWell(
                          onTap: () => setState(() => _selected = p),
                          child: Container(
                            color: selected
                                ? Theme.of(context).colorScheme.primary.withOpacity(0.06)
                                : null,
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: ListTile(
                              leading: const Icon(Icons.description_outlined),
                              title: Text(p.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (p.tags.isNotEmpty) Text(p.tags.join(' • ')),
                                  if (p.structured.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 6.0),
                                      child: Text(
                                        p.structured,
                                        maxLines: 3,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                ],
                              ),
                              trailing: selected
                                  ? const Icon(Icons.check_circle, color: Colors.green)
                                  : const Icon(Icons.chevron_right),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                ],

                FilledButton.icon(
                  onPressed: (_controller.text.trim().isNotEmpty && _selected != null) ? _saveLocally : null,
                  icon: Icon(_selected == null ? Icons.search : Icons.save),
                  label: Text(_selected == null ? 'Sélectionnez une piste' : 'Créer le dossier'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
