// lib/services/libelle_service.dart
import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import 'package:hive_flutter/hive_flutter.dart';

/// Empilement de catégories résolu (CAT1 → CAT4)
class FoundCats {
  final String cat1;
  final String cat2;
  final String cat3;
  final String cat4;

  const FoundCats({
    required this.cat1,
    required this.cat2,
    required this.cat3,
    required this.cat4,
  });

  Map<String, dynamic> toJson() => {
        'cat1': cat1,
        'cat2': cat2,
        'cat3': cat3,
        'cat4': cat4,
      };

  static FoundCats fromJson(Map<String, dynamic> m) => FoundCats(
        cat1: (m['cat1'] ?? 'Autres').toString(),
        cat2: (m['cat2'] ?? 'Autres').toString(),
        cat3: (m['cat3'] ?? 'Autres').toString(),
        cat4: (m['cat4'] ?? 'Autres').toString(),
      );

  @override
  String toString() => 'FoundCats($cat1 > $cat2 > $cat3 > $cat4)';
}

/// Règle de détection (import CSV / alias) basée sur des mots-clés
class LabelRule {
  final List<String> keywords; // mots/expressions à détecter dans le libellé
  final FoundCats cats;

  LabelRule({required this.keywords, required this.cats});

  Map<String, dynamic> toJson() => {
        'keywords': keywords,
        'cats': cats.toJson(),
      };

  static LabelRule fromJson(Map<String, dynamic> m) => LabelRule(
        keywords: (m['keywords'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList(),
        cats: FoundCats.fromJson(
            (m['cats'] as Map?)?.cast<String, dynamic>() ?? const {}),
      );
}

class LibelleService {
  // ------------------ PERSISTENCE ------------------
  static const String _boxName = '_libelles_box_v1';
  static const String _kCatMap = 'catmap';  // JSON {cat1: [cat2,...]}
  static const String _kRules  = 'rules';   // JSON [ {keywords:[], cats:{...}}, ... ]
  static const String _kStacks = 'stacks';  // JSON {cat2: FoundCatsJson}

  /// Catégories: CAT1 -> liste de CAT2
  static Map<String, List<String>> _catMap = {};

  /// Règles de détection (import CSV & alias)
  static List<LabelRule> _rules = [];

  /// Empilements explicites par CAT2 (si l’utilisateur force/ajoute une CAT2)
  static Map<String, Map<String, dynamic>> _stacks = {}; // cat2 -> FoundCats JSON

  // ------------------ API PUBLIQUE ------------------

  /// Tous les CAT1 (triés)
  static List<String> get allCat1 {
    final list = _catMap.keys.toList();
    list.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return list;
  }

  /// Sous-catégories (CAT2) pour un CAT1 donné (triées)
  static List<String> subFor(String? cat1) {
    if (cat1 == null || cat1.isEmpty) return const [];
    final list = List<String>.from(_catMap[cat1] ?? const []);
    list.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return list;
  }

  /// Alias rétrocompatible utilisé par le code existant
  static List<String> cat2ForCat1(String? cat1) => subFor(cat1);

  /// Trouve le parent CAT1 d’une CAT2 (si connue)
  static String? parentCat1OfCat2(String? cat2) {
    if (cat2 == null || cat2.trim().isEmpty) return null;
    final normC2 = _norm(cat2);
    for (final entry in _catMap.entries) {
      for (final c2 in entry.value) {
        if (_norm(c2) == normC2) return entry.key;
      }
    }
    return null;
  }

  /// Résout l’empilement depuis une CAT2 (utilise _stacks si présent, sinon heuristique)
  static FoundCats resolveFromCat2(String cat2) {
    // 1) Empilement explicite enregistré ?
    final saved = _stacks[cat2];
    if (saved != null) {
      return FoundCats.fromJson(saved);
    }

    // 2) Parent CAT1 connu ?
    final p = parentCat1OfCat2(cat2) ?? 'Autres';

    // 3) Règle qui cible directement cette CAT2 ?
    for (final r in _rules) {
      if (_norm(r.cats.cat2) == _norm(cat2)) {
        return FoundCats(
          cat1: p,
          cat2: r.cats.cat2,
          cat3: r.cats.cat3,
          cat4: r.cats.cat4,
        );
      }
    }

    // 4) Défaut
    return FoundCats(cat1: p, cat2: cat2, cat3: 'Autres', cat4: 'Autres');
  }

  /// Rétrocompat: certain code appelle stackForCat2(cat2)
  static FoundCats stackForCat2(String cat2) => resolveFromCat2(cat2);

  /// Détection par texte libre (libellé) — via règles
  static FoundCats? findByFreeText(String? text) {
    if (text == null || text.trim().isEmpty) return null;
    final t = _norm(text);

    // Prioriser les règles avec le plus de mots-clés
    final sorted = List<LabelRule>.from(_rules)
      ..sort((a, b) => b.keywords.length.compareTo(a.keywords.length));

    for (final r in sorted) {
      for (final k in r.keywords) {
        final nk = _norm(k);
        if (nk.isNotEmpty && t.contains(nk)) {
          return r.cats;
        }
      }
    }
    return null;
  }

  /// Alias rétrocompatible pour l’ancien code
  static FoundCats? findByAlias(String? text) => findByFreeText(text);

  /// Helper attendu par l’UI d’entrée : tente résolution via libellé
  static Future<FoundCats?> stackForLabel(String label) async {
    await _ensureBox(); // idempotent
    return findByFreeText(label);
  }

  /// Toutes les CAT2 connues (issues de _catMap ET des _stacks), triées, "Autres" en tête.
  static List<String> allCat2Global() {
    final s = <String>{};
    for (final list in _catMap.values) {
      for (final c2 in list) {
        if (c2.trim().isNotEmpty) s.add(c2.trim());
      }
    }
    for (final c2 in _stacks.keys) {
      if (c2.trim().isNotEmpty) s.add(c2.trim());
    }
    final out = s.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    if (!out.contains('Autres')) out.insert(0, 'Autres');
    return out;
  }

  // ------------------ CHARGEMENT DES ASSETS ------------------

  /// Tente de charger l’asset avec/sans accent.
  static Future<Map<String, dynamic>?> _loadJsonAssetFlexible() async {
    for (final path in const ['assets/libelles.json', 'assets/libellés.json']) {
      try {
        final raw = await rootBundle.loadString(path);
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) return decoded;
        // Si c'est une List de règles anciennes, on l'emballe
        if (decoded is List) return {'rules': decoded};
      } catch (_) {/* continue si échec */}
    }
    return null; // rien trouvé
  }

  /// Chargement initial (asset + surcharges utilisateur si présentes)
  static Future<void> loadLibellesFromAsset() async {
    await _ensureBox();
    final box = Hive.box<String>(_boxName);

    // 1) Charger version persistée si existante
    final savedCatMap = box.get(_kCatMap);
    final savedRules  = box.get(_kRules);
    final savedStacks = box.get(_kStacks);

    if (savedCatMap != null) {
      try {
        final decoded = jsonDecode(savedCatMap) as Map<String, dynamic>;
        _catMap = decoded.map((k, v) => MapEntry(k, List<String>.from(v)));
      } catch (_) {
        _catMap = {};
      }
    }
    if (savedRules != null) {
      try {
        final arr = (jsonDecode(savedRules) as List<dynamic>)
            .map((e) => LabelRule.fromJson((e as Map).cast<String, dynamic>()))
            .toList();
        _rules = arr;
      } catch (_) {
        _rules = [];
      }
    }
    if (savedStacks != null) {
      try {
        final m = (jsonDecode(savedStacks) as Map<String, dynamic>)
            .map((k, v) => MapEntry(k, (v as Map).cast<String, dynamic>()));
        _stacks = m;
      } catch (_) {
        _stacks = {};
      }
    }

    // 2) Charger l’asset (si dispo) et fusionner non-destructivement
    try {
      final decoded = await _loadJsonAssetFlexible();
      if (decoded != null) {
        // --- Ton format { meta, categories, labels } ---
        if (decoded['categories'] is Map<String, dynamic>) {
          final categories = decoded['categories'] as Map<String, dynamic>;

          // a) injecter CAT1 -> [CAT2]
          categories.forEach((c1, list) {
            final subs = (list as List).map((e) => e.toString()).toList();
            _catMap.putIfAbsent(c1, () => <String>[]);
            for (final c2 in subs) {
              if (!_catMap[c1]!.any((e) => _norm(e) == _norm(c2))) {
                _catMap[c1]!.add(c2);
              }
            }
          });

          // b) labels (clé = libellé/CAT2, valeur = [CAT1, CAT2, CAT3, CAT4])
          if (decoded['labels'] is Map<String, dynamic>) {
            final labels = decoded['labels'] as Map<String, dynamic>;
            for (final entry in labels.entries) {
              final lbl = entry.key.toString();
              final arr = (entry.value as List).map((e) => e.toString()).toList();
              if (arr.length >= 4) {
                final c1 = arr[0], c2 = arr[1], c3 = arr[2], c4 = arr[3];

                // Empilement explicite
                _stacks[c2] = FoundCats(cat1: c1, cat2: c2, cat3: c3, cat4: c4).toJson();

                // S’assurer que la CAT2 est listée sous son CAT1
                _catMap.putIfAbsent(c1, () => <String>[]);
                if (!_catMap[c1]!.any((e) => _norm(e) == _norm(c2))) {
                  _catMap[c1]!.add(c2);
                }

                // Règle simple sur le libellé (meilleure auto-détection)
                await addRule(
                  keywords: [lbl],
                  cats: FoundCats(cat1: c1, cat2: c2, cat3: c3, cat4: c4),
                );
              }
            }
          }
        }

        // --- Ancien format mixte {CAT1: [CAT2...]} / {CAT1:{sub:[...]}} + rules ---
        if (decoded['categories'] == null) {
          final catsFromAsset = <String, List<String>>{};
          decoded.forEach((k, v) {
            if (k == 'rules' || k == 'meta') return;
            if (v is Map<String, dynamic> && v['sub'] is List) {
              catsFromAsset[k] = List<String>.from(v['sub'] as List);
            } else if (v is List) {
              catsFromAsset[k] = List<String>.from(v);
            }
          });
          catsFromAsset.forEach((c1, list) {
            _catMap.putIfAbsent(c1, () => <String>[]);
            for (final c2 in list) {
              if (!_catMap[c1]!.any((e) => _norm(e) == _norm(c2.toString()))) {
                _catMap[c1]!.add(c2.toString());
              }
            }
          });

          if (decoded['rules'] is List) {
            final rulesFromAsset = (decoded['rules'] as List<dynamic>)
                .whereType<Map>()
                .map((e) => LabelRule.fromJson(e.cast<String, dynamic>()))
                .toList();
            _mergeRules(rulesFromAsset);
          }
        }
      }
    } catch (_) {
      // pas d’asset: ok
    }

    // 3) Règles de secours si rien trouvé
    if (_rules.isEmpty) {
      _rules = _defaultRules();
    }

    // 4) Sauvegardes initiales si absentes
    if (savedCatMap == null) await _saveCatMap();
    if (savedRules  == null) await _saveRules();
    if (savedStacks == null) await _saveStacks();
  }

  /// Ajoute CAT1 s’il n’existe pas
  static Future<void> addCat1IfMissing(String cat1) async {
    final c = cat1.trim();
    if (c.isEmpty) return;
    if (!_catMap.containsKey(c)) {
      _catMap[c] = <String>[];
      await _saveCatMap();
    }
  }

  /// Ajoute une CAT2 sous un CAT1 (utilisé par “Autre…”)
  static Future<void> addSub(String cat1, String cat2) async {
    final c1 = cat1.trim();
    final c2 = cat2.trim();
    if (c1.isEmpty || c2.isEmpty) return;

    _catMap.putIfAbsent(c1, () => <String>[]);
    final list = _catMap[c1]!;
    if (!list.any((e) => _norm(e) == _norm(c2))) {
      list.add(c2);
      await _saveCatMap();
    }
  }

  static Future<void> removeSub(String cat1, String cat2) async {
    final list = _catMap[cat1];
    if (list == null) return;
    list.removeWhere((e) => _norm(e) == _norm(cat2));
    await _saveCatMap();
  }

  static Future<void> renameSub(
      String cat1, String oldName, String newName) async {
    final list = _catMap[cat1];
    if (list == null) return;
    final idx = list.indexWhere((e) => _norm(e) == _norm(oldName));
    if (idx >= 0) {
      list[idx] = newName.trim();
      await _saveCatMap();
    }
  }

  static Future<void> renameCat1(String oldName, String newName) async {
    if (!_catMap.containsKey(oldName)) return;
    final subs = _catMap.remove(oldName);
    _catMap[newName] = subs ?? <String>[];
    await _saveCatMap();
  }

  /// crée/actualise l’empilement complet pour une (CAT1, CAT2, [CAT3], [CAT4]).
  /// Optionnel: aliasKeywords pour enregistrer une règle de détection.
  static Future<void> upsertMapping({
    required String cat1,
    required String cat2,
    String? cat3,
    String? cat4,
    List<String>? aliasKeywords,
  }) async {
    final c1 = cat1.trim();
    final c2 = cat2.trim();
    final c3 = (cat3 ?? 'Autres').trim();
    final c4 = (cat4 ?? 'Autres').trim();
    if (c1.isEmpty || c2.isEmpty) return;

    await addSub(c1, c2);
    _stacks[c2] = FoundCats(cat1: c1, cat2: c2, cat3: c3, cat4: c4).toJson();
    await _saveStacks();

    if (aliasKeywords != null && aliasKeywords.isNotEmpty) {
      await addRule(
        keywords: aliasKeywords,
        cats: FoundCats(cat1: c1, cat2: c2, cat3: c3, cat4: c4),
      );
    }
  }

  /// Renomme une CAT2 (dans toutes les CAT1 si besoin) + met à jour stacks & rules
  static Future<void> renameCat2(String oldName, String newName) async {
    final o = oldName.trim();
    final n = newName.trim();
    if (o.isEmpty || n.isEmpty) return;

    // Maj dans toutes les listes CAT1 -> CAT2
    for (final entry in _catMap.entries) {
      final list = entry.value;
      final idx = list.indexWhere((e) => _norm(e) == _norm(o));
      if (idx != -1) list[idx] = n;
    }

    // Maj stacks
    final old = _stacks.remove(o);
    if (old != null) {
      final fc = FoundCats.fromJson(old);
      _stacks[n] = FoundCats(
        cat1: fc.cat1,
        cat2: n,
        cat3: fc.cat3,
        cat4: fc.cat4,
      ).toJson();
    }

    // Maj rules pointant sur cette CAT2
    for (var i = 0; i < _rules.length; i++) {
      final r = _rules[i];
      if (_norm(r.cats.cat2) == _norm(o)) {
        _rules[i] = LabelRule(
          keywords: r.keywords,
          cats: FoundCats(
            cat1: r.cats.cat1,
            cat2: n,
            cat3: r.cats.cat3,
            cat4: r.cats.cat4,
          ),
        );
      }
    }

    await _saveCatMap();
    await _saveStacks();
    await _saveRules();
  }

  /// Supprime une CAT2 sous un CAT1 donné + nettoie stacks & rules associées
  static Future<void> removeCat2(String cat1, String cat2) async {
    final c1 = cat1.trim();
    final c2 = cat2.trim();
    if (c1.isEmpty || c2.isEmpty) return;

    await removeSub(c1, c2);

    // Supprime l’empilement explicite
    _stacks.removeWhere((k, _) => _norm(k) == _norm(c2));

    // Supprime les règles qui menaient à cette CAT2
    _rules.removeWhere((r) => _norm(r.cats.cat2) == _norm(c2));

    await _saveStacks();
    await _saveRules();
  }

  /// Ajoute rapidement une règle (ex: depuis l’UI après saisie manuelle)
  static Future<void> addRule({
    required List<String> keywords,
    required FoundCats cats,
  }) async {
    final cleaned =
        keywords.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (cleaned.isEmpty) return;

    final normSet = cleaned.map(_norm).toSet();
    final already = _rules.any((r) {
      final rset = r.keywords.map(_norm).toSet();
      return rset.length == normSet.length && rset.containsAll(normSet);
    });
    if (already) return;

    _rules.add(LabelRule(keywords: cleaned, cats: cats));
    await _saveRules();

    // S’assurer que la CAT2 existe / est liée
    await addSub(cats.cat1, cats.cat2);
    // Enregistrer l’empilement si absent
    _stacks.putIfAbsent(cats.cat2, () => cats.toJson());
    await _saveStacks();
  }

  // ------------------ PERSISTENCE INTERNE ------------------

  static Future<void> _saveCatMap() async {
    await _ensureBox();
    final box = Hive.box<String>(_boxName);
    await box.put(_kCatMap, jsonEncode(_catMap));
  }

  static Future<void> _saveRules() async {
    await _ensureBox();
    final box = Hive.box<String>(_boxName);
    final arr = _rules.map((r) => r.toJson()).toList();
    await box.put(_kRules, jsonEncode(arr));
  }

  static Future<void> _saveStacks() async {
    await _ensureBox();
    final box = Hive.box<String>(_boxName);
    await box.put(_kStacks, jsonEncode(_stacks));
  }

  static Future<void> _ensureBox() async {
    if (!Hive.isBoxOpen(_boxName)) {
      await Hive.openBox<String>(_boxName);
    }
  }

  static void _mergeRules(List<LabelRule> more) {
    for (final r in more) {
      final newKeySet = r.keywords.map(_norm).toSet();
      final already = _rules.any((ex) {
        final exSet = ex.keywords.map(_norm).toSet();
        return exSet.length == newKeySet.length && exSet.containsAll(newKeySet);
      });
      if (!already) _rules.add(r);
    }
  }

  // ------------------ OUTILS ------------------

  /// Normalisation: minuscule, sans accents, espaces compactés
  static String _norm(String s) {
    var out = s.toLowerCase();
    const repl = {
      'à': 'a', 'â': 'a', 'ä': 'a', 'á': 'a', 'ã': 'a', 'å': 'a',
      'ç': 'c',
      'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
      'í': 'i', 'ì': 'i', 'ï': 'i', 'î': 'i',
      'ñ': 'n',
      'ö': 'o', 'ô': 'o', 'ò': 'o', 'ó': 'o', 'õ': 'o',
      'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u',
      'ÿ': 'y',
    };
    repl.forEach((k, v) => out = out.replaceAll(k, v));
    out = out.replaceAll(RegExp(r'[^a-z0-9]+'), ' ');
    out = out.replaceAll(RegExp(r'\s+'), ' ').trim();
    return out;
  }

  /// Règles de secours (fallback)
  static List<LabelRule> _defaultRules() {
    FoundCats fc(String c1, String c2, String c3, String c4) =>
        FoundCats(cat1: c1, cat2: c2, cat3: c3, cat4: c4);

    return [
      LabelRule(
        keywords: ['intermarche','lidl','courses','auchan st priest','super u','marie blachere','boulangerie'],
        cats: fc('Quotidien', '3', 'Alimentation', 'Alimentation'),
      ),
      LabelRule(
        keywords: ['gasole','gasoil','essence','station','joinville gasole'],
        cats: fc('Quotidien', 'Gasole', 'Auto', 'Auto'),
      ),
      LabelRule(
        keywords: ['autoroute','aprr','asf','peage'],
        cats: fc('Loisirs', 'Sorties / vacances', 'Loisirs', 'Loisirs'),
      ),
      LabelRule(
        keywords: ['netflix'],
        cats: fc('Loisirs', 'Netflix', 'Abonnement', 'Abonnement'),
      ),
      LabelRule(
        keywords: ['molotov'],
        cats: fc('Loisirs', 'Molotov', 'Abonnement', 'Abonnement'),
      ),
      LabelRule(
        keywords: ['amazon','amazon payments'],
        cats: fc('Loisirs', 'Amazon', 'Loisirs', 'Loisirs'),
      ),
      LabelRule(
        keywords: ['edf'],
        cats: fc('Dépenses Fixes', 'EDF', 'Energie', 'Energie'),
      ),
      LabelRule(
        keywords: ['orange internet'],
        cats: fc('Dépenses Fixes', 'Abonnement Internet', 'Abonnement', 'Abonnement'),
      ),
      LabelRule(
        keywords: ['bouygues telecom','sfr','prelevement sfr'],
        cats: fc('Dépenses Fixes', 'Abonnement Tél', 'Abonnement', 'Abonnement'),
      ),
      LabelRule(
        keywords: ['assurance auto','acm iard auto','point s','norauto','dekra','revision auto'],
        cats: fc('Dépenses Fixes', 'Assurance Auto', 'Assurance', 'Assurance'),
      ),
      LabelRule(
        keywords: ['assurance maison','acm iard','iard'],
        cats: fc('Dépenses Fixes', 'Assurance Maison', 'Assurance', 'Assurance'),
      ),
      LabelRule(
        keywords: ['veolia'],
        cats: fc('Dépenses Fixes', 'veolia', 'Energie', 'Energie'),
      ),
      LabelRule(
        keywords: ['impot','impot revenu','taxe fonciere'],
        cats: fc('IMPOTS', 'impôt revenu', 'Impôt', 'Impôt'),
      ),
      LabelRule(
        keywords: ['pharmacie'],
        cats: fc('Quotidien', 'pharmacie', 'Soins', 'Santé'),
      ),
      LabelRule(
        keywords: ['coiffeur','di nola hair'],
        cats: fc('Quotidien', 'coiffeur', 'Habillement / Coiffeur', 'Loisirs'),
      ),
      LabelRule(
        keywords: ['parking','pkg'],
        cats: fc('Quotidien', 'parking', 'Auto', 'Assurance'),
      ),
      LabelRule(
        keywords: ['grand large','repas midi','le 32','snack la rize','restaurant','restau'],
        cats: fc('Quotidien', 'repas midi', 'Alimentation', 'Alimentation'),
      ),
      LabelRule(
        keywords: ['salaire'],
        cats: fc('Rétributions', 'salaire', 'Rétributions', 'Rétributions'),
      ),
      // Placements
      LabelRule(
        keywords: ['predica','prédica','pee','amundi'],
        cats: fc('Placement', 'Placement', 'Placement', 'Placement'),
      ),
      // Divers
      LabelRule(
        keywords: ['lemb','lembrethe','lemberthe','snc family'],
        cats: fc('Divers', 'Autres', 'Divers', 'Divers'),
      ),
    ];
  }
}