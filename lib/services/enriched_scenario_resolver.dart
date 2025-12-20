// lib/services/enriched_scenario_resolver.dart
// Charge le JSON enrichi depuis assets/assistant_scenarios_enrichi.json
// et propose un findBestMatch() robuste (exact + fallback par tokens).

import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import 'package:collection/collection.dart';

class EnrichedScenario {
  final String categorie;
  final String sousCategorie;
  final String scenario;
  final String descriptionBreve;
  final String postureDetaillee;
  final String risquesDetaillees;
  final String escaladeDetaillee;
  final String scriptEntretienRecadrage;
  final String checklistPreuves;
  final String messagesTypes;
  final String declencheursRh;
  final String planSuiviDetaille;
  final String ficheActionOperatoire;
  final String noteTemplateMarkdown;

  EnrichedScenario({
    required this.categorie,
    required this.sousCategorie,
    required this.scenario,
    required this.descriptionBreve,
    required this.postureDetaillee,
    required this.risquesDetaillees,
    required this.escaladeDetaillee,
    required this.scriptEntretienRecadrage,
    required this.checklistPreuves,
    required this.messagesTypes,
    required this.declencheursRh,
    required this.planSuiviDetaille,
    required this.ficheActionOperatoire,
    required this.noteTemplateMarkdown,
  });

  static EnrichedScenario fromJson(Map<String, dynamic> j) {
    String _s(String k) => (j[k] ?? '').toString();
    return EnrichedScenario(
      categorie: _s('categorie'),
      sousCategorie: _s('sous_categorie'),
      scenario: _s('scenario'),
      descriptionBreve: _s('description_breve'),
      postureDetaillee: _s('posture_detaillee'),
      risquesDetaillees: _s('risques_detaillees'),
      escaladeDetaillee: _s('escalade_detaillee'),
      scriptEntretienRecadrage: _s('script_entretien_recadrage'),
      checklistPreuves: _s('checklist_preuves'),
      messagesTypes: _s('messages_types'),
      declencheursRh: _s('declencheurs_rh'),
      planSuiviDetaille: _s('plan_suivi_detaille'),
      ficheActionOperatoire: _s('fiche_action_operatoire'),
      noteTemplateMarkdown: _s('note_template_markdown'),
    );
  }
}

class EnrichedScenarioResolver {
  EnrichedScenarioResolver._();
  static final EnrichedScenarioResolver instance = EnrichedScenarioResolver._();

  List<EnrichedScenario>? _cache;

  Future<void> _ensureLoaded({String assetPath = 'assets/assistant_scenarios_enrichi.json'}) async {
    if (_cache != null) return;
    final raw = await rootBundle.loadString(assetPath);
    final data = (json.decode(raw) as List).cast<Map>().cast<Map<String, dynamic>>();
    _cache = data.map((e) => EnrichedScenario.fromJson(e)).toList(growable: false);
  }

  /// Recherche le meilleur match.
  /// 1) match exact scenario + (cat|sousCat)
  /// 2) fallback par score de tokens
  Future<EnrichedScenario?> findBestMatch({
    required String scenario,
    String? categorie,
    String? sousCategorie,
  }) async {
    await _ensureLoaded();
    final items = _cache!;
    final scen = scenario.trim().toLowerCase();
    final cat = (categorie ?? '').trim().toLowerCase();
    final sous = (sousCategorie ?? '').trim().toLowerCase();

    // 1) Exact
    final exact = items.firstWhereOrNull((e) {
      final okScenario = e.scenario.trim().toLowerCase() == scen;
      if (!okScenario) return false;
      final okCat = cat.isEmpty || e.categorie.trim().toLowerCase() == cat;
      final okSous = sous.isEmpty || e.sousCategorie.trim().toLowerCase() == sous;
      return okCat || okSous;
    });
    if (exact != null) return exact;

    // 2) Fallback scoring
    Set<String> _tokens(String s) {
      final t = s
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9àâäçéèêëîïôöùûüÿœ\s-]'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim()
          .split(' ')
          .where((w) => w.length >= 3)
          .toSet();
      return t;
    }

    final qTokens = <String>{}
      ..addAll(_tokens(scen))
      ..addAll(_tokens(cat))
      ..addAll(_tokens(sous));

    if (qTokens.isEmpty) return null;

    EnrichedScenario? best;
    double bestScore = -1.0;

    for (final e in items) {
      final hay = [
        e.scenario,
        e.descriptionBreve,
        e.categorie,
        e.sousCategorie,
        e.postureDetaillee,
        e.risquesDetaillees,
      ].where((s) => s.trim().isNotEmpty).join(' ');
      final hTokens = _tokens(hay);

      final inter = qTokens.intersection(hTokens).length.toDouble();
      final uni = qTokens.union(hTokens).length.toDouble();
      final score = uni == 0 ? 0.0 : inter / uni; // Jaccard

      if (score > bestScore) {
        best = e;
        bestScore = score;
      }
    }

    // Seuil minimal pour éviter les faux-positifs
    return (bestScore >= 0.18) ? best : null;
  }
}
