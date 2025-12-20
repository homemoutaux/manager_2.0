import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Widget d’affichage d’un conseil + bouton “ℹ️ Info légale”.
/// Ne dépend plus du type `Scenario`. On passe les champs nécessaires en String.
class ScenarioAdviceView extends StatelessWidget {
  /// Titre du scénario (ex: “Gestion d’un conflit verbal”)
  final String scenarioTitle;

  /// Catégorie (ex: “Discipline”)
  final String categorie;

  /// Sous-catégorie (ex: “Conflits et incivilités”)
  final String sousCategorie;

  /// Texte du conseil (modèle court/moyen/long terme + questions d’entretien)
  final String advice;

  /// Références légales, séparées par retour ligne, “;” ou “|”
  final String refsLegalesWeb;

  /// Références “bonnes pratiques”, séparées pareil
  final String refsBonnesPratiquesWeb;

  /// Couleur d’accent optionnelle
  final Color? accentColor;

  const ScenarioAdviceView({
    super.key,
    required this.scenarioTitle,
    required this.categorie,
    required this.sousCategorie,
    required this.advice,
    this.refsLegalesWeb = '',
    this.refsBonnesPratiquesWeb = '',
    this.accentColor,
  });

  bool get _hasLegalInfo =>
      refsLegalesWeb.trim().isNotEmpty || refsBonnesPratiquesWeb.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final color = accentColor ?? Theme.of(context).colorScheme.primary;
    final catLine = [categorie, sousCategorie].where((s) => s.trim().isNotEmpty).join(' • ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // En-tête
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: CircleAvatar(
            backgroundColor: color.withOpacity(0.12),
            child: Icon(Icons.policy_outlined, color: color),
          ),
          title: Text(
            (scenarioTitle.isEmpty ? 'Conseil' : scenarioTitle),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(catLine),
        ),
        const SizedBox(height: 8),

        // Contenu (conseil rendu)
        Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.4),
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.all(12),
          child: SelectableText(
            advice.isEmpty ? '—' : advice,
            style: const TextStyle(height: 1.45, fontSize: 16),
          ),
        ),

        const SizedBox(height: 8),

        // Actions
        Row(
          children: [
            if (_hasLegalInfo)
              OutlinedButton.icon(
                onPressed: () => _showLegalSheet(context),
                icon: const Icon(Icons.info_outline),
                label: const Text('Info légale'),
              ),
            const Spacer(),
          ],
        ),
      ],
    );
  }

  void _showLegalSheet(BuildContext context) {
    final legals = _parseRefs(refsLegalesWeb);
    final best = _parseRefs(refsBonnesPratiquesWeb);

    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (legals.isNotEmpty) ...[
                  const Text('Références légales', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  ...legals.map((e) => _LinkTile(e)),
                  const SizedBox(height: 16),
                ],
                if (best.isNotEmpty) ...[
                  const Text('Bonnes pratiques / ressources', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  ...best.map((e) => _LinkTile(e)),
                ],
                if (legals.isEmpty && best.isEmpty)
                  const Text('Aucune référence fournie pour ce scénario.'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<String> _parseRefs(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return const [];
    // découpe sur sauts de ligne, point-virgule ou pipe
    final parts = s
        .split(RegExp(r'[\n;|]'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    return parts;
  }
}

class _LinkTile extends StatelessWidget {
  final String text;
  const _LinkTile(this.text);

  @override
  Widget build(BuildContext context) {
    final isUrl = text.startsWith('http://') || text.startsWith('https://');
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        isUrl ? Icons.link_outlined : Icons.article_outlined,
        size: 20,
      ),
      title: Text(
        text,
        style: TextStyle(
          color: isUrl ? Theme.of(context).colorScheme.primary : null,
          decoration: isUrl ? TextDecoration.underline : TextDecoration.none,
        ),
      ),
      onTap: isUrl ? () => _launch(text) : null,
    );
  }

  Future<void> _launch(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}
