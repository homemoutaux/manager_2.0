import '../services/enriched_scenario_resolver.dart';

/// Construit le markdown complet (dictée + conseils + script + marche à suivre)
class NoteMarkdownBuilder {
  /// Version combinée. Si `rich=true`, on inclut timeline, templates, checklist et script.
  static String buildCombined({
    required EnrichedScenario s,
    required String userDictation,
    bool rich = true,
  }) {
    final b = StringBuffer();

    // En-tête + dictée
    b.writeln('# ${s.scenario.isEmpty ? "Situation" : s.scenario}');
    if (userDictation.trim().isNotEmpty) {
      b.writeln('\n> **Dictée / Contexte utilisateur**');
      b.writeln('> ${userDictation.trim().replaceAll('\n', '\n> ')}\n');
    }

    // Condensé "à un coup d’œil"
    b.writeln('## 🧩 Condensé');
    b.writeln(wrapKV('Catégorie', '${s.categorie} / ${s.sousCategorie}'.trim().replaceAll(RegExp(r'^\s*/\s*'), '')));
    if (s.descriptionBreve.trim().isNotEmpty) {
      b.writeln(wrapKV('Description brève', s.descriptionBreve.trim()));
    }
    if (s.tags.trim().isNotEmpty) {
      b.writeln(wrapKV('Tags', s.tags.trim()));
    }

    // Posture
    if (s.postureConseillee.trim().isNotEmpty) {
      b.writeln('\n## 🧭 Posture recommandée');
      b.writeln(s.postureConseillee.trim());
    }

    // Recommandations détaillées + Risques + Escalade
    final reco = buildRecommendationsDetailed(s);
    final risques = buildRisksWithMitigations(s);
    final escalade = buildEscalationTriggers(s);

    if (reco.trim().isNotEmpty) {
      b.writeln('\n## ✅ Recommandations détaillées');
      b.writeln(reco);
    }
    if (risques.trim().isNotEmpty) {
      b.writeln('\n## ⚠️ Risques & parades');
      b.writeln(risques);
    }
    if (escalade.trim().isNotEmpty) {
      b.writeln('\n## 📣 Escalade / Points d’alerte');
      b.writeln(escalade);
    }

    // Pièces à conserver / métriques / références
    final pieces = buildEvidenceList(s);
    if (pieces.trim().isNotEmpty) {
      b.writeln('\n## 📎 Pièces à conserver');
      b.writeln(pieces);
    }
    if (s.metriquesSuivi.trim().isNotEmpty) {
      b.writeln('\n## 📏 Métriques de suivi');
      b.writeln(listify(s.metriquesSuivi));
    }
    if (s.refsLegalesWeb.trim().isNotEmpty || s.refsBonnesPratiquesWeb.trim().isNotEmpty) {
      b.writeln('\n## 🔎 Références');
      if (s.refsLegalesWeb.trim().isNotEmpty) {
        b.writeln('**Légales :**\n${listify(s.refsLegalesWeb)}');
      }
      if (s.refsBonnesPratiquesWeb.trim().isNotEmpty) {
        b.writeln('\n**Bonnes pratiques :**\n${listify(s.refsBonnesPratiquesWeb)}');
      }
    }

    // === Version enrichie : marche à suivre + templates + checklist + script
    if (rich) {
      final timeline = buildTimeline(s);
      final templates = buildCommunicationTemplates(s);
      final checklist = buildFollowupChecklist(s);
      final script = buildConversationScript(s, userDictation);

      if (timeline.trim().isNotEmpty) {
        b.writeln('\n## ⏱️ Processus d’alerte et marche à suivre');
        b.writeln(timeline);
      }
      if (templates.trim().isNotEmpty) {
        b.writeln('\n## ✉️ Trames de communication');
        b.writeln(templates);
      }
      if (checklist.trim().isNotEmpty) {
        b.writeln('\n## ☑️ Checklist de suivi');
        b.writeln(checklist);
      }
      if (script.trim().isNotEmpty) {
        b.writeln('\n---\n');
        b.writeln('## 🎙️ Script d’entretien (guide pas-à-pas)');
        b.writeln(script);
      }
    }

    return b.toString().trim();
  }

  // === Sections utilisées par le panel ===

  static String wrapSection(String title, String body) {
    final t = title.trim();
    final b = body.trim();
    if (b.isEmpty) return '### $t\n_Aucun contenu_';
    return '### $t\n$b';
    }

  static String buildRecommendationsDetailed(EnrichedScenario s) {
    // On enrichit “posture + étapes clés” en points d’action concrets
    final items = <String>[];
    if (s.etapesCles.trim().isNotEmpty) {
      items.addAll(bulletize(s.etapesCles));
    }
    // Ajout d’actions transverses toujours utiles
    items.addAll([
      'Vérifier les faits (témoins, traces écrites, vidéos si politique interne le permet).',
      'Reformuler en entretien pour valider la compréhension des faits et des attentes.',
      'Acter par écrit les engagements/échéances (compte rendu).',
      if (s.piecesAConserver.trim().isNotEmpty)
        'Archiver immédiatement les **pièces** référencées (voir section Pièces à conserver).',
    ]);
    return items.isEmpty ? '' : items.map((e) => '- $e').join('\n');
  }

  static String buildRisksWithMitigations(EnrichedScenario s) {
    final risks = bulletize(s.risques);
    if (risks.isEmpty) return '';
    final out = StringBuffer();
    for (final r in risks) {
      out.writeln('- **$r** — _parades :_ ');
      out.writeln('  - Clarifier le cadre (charte, règlement, droit local).');
      out.writeln('  - Tracer les échanges et décisions (compte rendu daté).');
      out.writeln('  - Évaluer la nécessité d’une **escalade RH/Juridique** si récidive ou gravité.');
    }
    return out.toString().trim();
  }

  static String buildTimeline(EnrichedScenario s) {
    // Gabarit générique + ancrages si disponibles
    final t0 = [
      'Sécuriser le contexte immédiat (cesser le comportement, apaiser).',
      'Recueillir les faits **objectifs** (qui, quoi, quand, où, sources).',
      if (s.piecesAConserver.trim().isNotEmpty) 'Sauvegarder les **preuves** (voir Pièces).',
    ];
    final d1 = [
      'Entretien(s) de recadrage individuel : rappeler les règles, écouter, fixer des attentes claires.',
      'Envoyer un **compte rendu** écrit avec engagements et échéances.',
    ];
    final d3 = [
      'Point de suivi : vérifier l’évolution concrète, documenter.',
      'Si récidive ou faits graves : **escalade** selon la section dédiée.',
    ];
    return '''
### T0 (immédiat)
${t0.map((e) => '- $e').join('\n')}

### Sous 24 h
${d1.map((e) => '- $e').join('\n')}

### Sous 48–72 h
${d3.map((e) => '- $e').join('\n')}
'''.trim();
  }

  static String buildEvidenceList(EnrichedScenario s) {
    final base = bulletize(s.piecesAConserver);
    final plus = [
      'Comptes rendus d’entretien signés ou accusés de réception.',
      'Chronologie des faits (dates/heures) et personnes présentes.',
    ];
    final all = {...base, ...plus};
    return all.isEmpty ? '' : all.map((e) => '- $e').join('\n');
  }

  static String buildCommunicationTemplates(EnrichedScenario s) {
    return '''
**Invitation à entretien (exemple)**  
> Objet : Entretien de recadrage — ${s.scenario}  
> Bonjour,  
> Suite à [faits], je vous propose un échange le [date/heure].  
> L’objectif : rappeler le cadre et convenir d’actions concrètes.  
> Bien cordialement.

**Compte rendu d’entretien (exemple)**  
> Contexte rappelé, faits constatés, règles applicables.  
> Engagements : … / Échéances : … / Indicateurs : …  
> Prochain point : [date].
'''.trim();
  }

  static String buildEscalationTriggers(EnrichedScenario s) {
    final esc = bulletize(s.escaladeVers);
    final base = [
      'Faits répétés malgré recadrage.',
      'Indices de harcèlement / discrimination / violence.',
      'Risque santé/sécurité immédiat.',
    ];
    final all = {...esc, ...base};
    return all.map((e) => '- $e').join('\n');
  }

  static String buildFollowupChecklist(EnrichedScenario s) {
    final items = <String>{
      'Les faits sont documentés (sources, dates).',
      'La règle interne applicable est rappelée.',
      'Un compte rendu écrit a été envoyé.',
      'Un point de suivi est planifié.',
      if (s.metriquesSuivi.trim().isNotEmpty) 'Les métriques à suivre sont définies.',
    };
    return items.isEmpty ? '' : items.map((e) => '- [ ] $e').join('\n');
  }

  static String buildMetrics(EnrichedScenario s) {
    if (s.metriquesSuivi.trim().isNotEmpty) {
      return listify(s.metriquesSuivi);
    }
    return '- Diminution des incidents rapportés\n- Respect des délais/engagements\n- Feedback 360° post-action';
  }

  static String buildConversationScript(EnrichedScenario s, String userDictation) {
    final intro = '''
**Ouverture**
- Merci d’être présent·e. Cet échange vise à clarifier la situation et aligner des actions concrètes.
- Rappel du contexte : ${s.descriptionBreve.isEmpty ? '[à préciser]' : s.descriptionBreve}.
${userDictation.trim().isNotEmpty ? '- Contexte utilisateur : ' + userDictation.trim() : ''}

**Règle / Attendus**
- Rappel des règles applicables (charte, règlement, droit local).
- Pourquoi c’est important pour l’équipe / l’entreprise.
''';

    final coeur = '''
**Faits objectifs**
- Qui / quoi / quand / où (sans jugement).
- Impact sur l’équipe / le service / le client.

**Écoute**
- « Qu’est-ce que vous retenez des faits ? »
- « Qu’est-ce qui, de votre point de vue, a conduit à cette situation ? »
''';

    final decisions = '''
**Décisions & Engagements**
- Attendus clairs (comportements, délais).
- Accompagnement nécessaire : formation, médiation, plan d’action.
- Échéances + Indicateurs (voir Métriques).

**Clôture**
- Synthèse : qui fait quoi / pour quand.
- Prochain point de suivi à [date].
- Envoi d’un compte rendu écrit.
''';

    return '''
### Trame d’entretien de recadrage
$intro

$coeur

$decisions
'''.trim();
  }

  // === petites helpers markdown ===

  static String listify(String raw) {
    final bullets = bulletize(raw);
    return bullets.isEmpty ? raw.trim() : bullets.map((e) => '- $e').join('\n');
  }

  static Set<String> bulletize(String raw) {
    final t = raw.trim();
    if (t.isEmpty) return {};
    // on découpe sur lignes / points / puces
    final parts = t
        .replaceAll('\r', '\n')
        .split(RegExp(r'[\n•\-–]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet();
    return parts;
  }

  static String wrapKV(String k, String v) {
    final vv = v.trim();
    if (vv.isEmpty) return '';
    return '- **$k :** $vv';
  }
}
