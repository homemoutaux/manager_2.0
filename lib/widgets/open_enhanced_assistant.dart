import 'package:flutter/material.dart';
import '../assistant_manager_module.dart'; // SituationAssistantSheet
import '../services/enriched_scenario_resolver.dart';
import '../widgets/enhanced_advice_panel.dart';

class OpenEnhancedAssistantButton extends StatelessWidget {
  const OpenEnhancedAssistantButton({super.key});

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      icon: const Icon(Icons.support_agent_outlined),
      label: const Text('TASKS (assistant IA)'),
      onPressed: () async {
        await showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          builder: (_) => SituationAssistantSheet(
            onValidated: (result) async {
              final enriched = await EnrichedScenarioResolver.instance.findBestMatch(
                scenario: result.scenario.scenario,
                categorie: result.scenario.categorie,
                sousCategorie: result.scenario.sousCategorie,
              );
              if (enriched == null) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Fiche enrichie introuvable — affichage minimal.')),
                  );
                }
                return;
              }
              if (!context.mounted) return;
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => EnhancedAdvicePanel(
                    scenario: enriched,
                    userDictation: result.originalText,
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
