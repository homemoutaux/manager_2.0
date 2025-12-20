// lib/models/ia_scenario.dart
import 'package:flutter/foundation.dart';

@immutable
class IAScenario {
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

  const IAScenario({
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

  factory IAScenario.fromJson(Map<String, dynamic> j) {
    String _s(String k) => (j[k] ?? '').toString();
    return IAScenario(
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
