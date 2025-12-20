import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import '../services/enriched_scenario_resolver.dart';
import '../utils/note_markdown_builder.dart';
import '../services/glossary_resolver.dart';

/// Panneau enrichi : plus d’onglets + contenu “prêt à l’emploi”
class EnhancedAdvicePanel extends StatefulWidget {
  final EnrichedScenario scenario;
  final String userDictation;
  final Future<void> Function(String markdown)? onInsertIntoNote;

  const EnhancedAdvicePanel({
    super.key,
    required this.scenario,
    required this.userDictation,
    this.onInsertIntoNote,
  });

  @override
  State<EnhancedAdvicePanel> createState() => _EnhancedAdvicePanelState();
}

class _EnhancedAdvicePanelState extends State<EnhancedAdvicePanel>
    with TickerProviderStateMixin {
  late final TabController _tab;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 9, vsync: this);
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  Widget _md(String text) {
    return Markdown(
      data: text.isEmpty ? '_Aucun contenu_' : text,
      selectable: true,
      softLineBreak: true,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
        h1: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        h2: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        h3: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        p: const TextStyle(fontSize: 14, height: 1.35),
        listBulletPadding: const EdgeInsets.only(left: 6),
        blockquotePadding: const EdgeInsets.only(left: 12),
        blockquoteDecoration: BoxDecoration(
          color: Colors.black12, borderRadius: BorderRadius.circular(6),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.scenario;

    // Contenus enrichis (dérivés) – restent 100% offline, à partir des champs existants
    final recoDetaillees = NoteMarkdownBuilder.buildRecommendationsDetailed(s);
    final risquesMitigation = NoteMarkdownBuilder.buildRisksWithMitigations(s);
    final timeline = NoteMarkdownBuilder.buildTimeline(s);
    final pieces = NoteMarkdownBuilder.buildEvidenceList(s);
    final templates = NoteMarkdownBuilder.buildCommunicationTemplates(s);
    final escalade = NoteMarkdownBuilder.buildEscalationTriggers(s);
    final checklist = NoteMarkdownBuilder.buildFollowupChecklist(s);
    final metrics = NoteMarkdownBuilder.buildMetrics(s);
    final script = NoteMarkdownBuilder.buildConversationScript(s, widget.userDictation);

    return Scaffold(
      appBar: AppBar(
        title: Text(s.scenario.isEmpty ? 'Conseils' : s.scenario),
        actions: [
          IconButton(
            tooltip: 'Voir les définitions liées',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () async {
              final s = widget.scenario;
              // On reconstruit la réponse longue complète (dictée + script).
              final combined = NoteMarkdownBuilder.buildCombined(
                s: s,
                userDictation: widget.userDictation,
                rich: true,
              );
              final entries = await GlossaryResolver.instance.entriesForText(combined);
              if (!context.mounted) return;
              if (entries.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Aucune définition spécifique trouvée pour cette réponse.')),
                );
                return;
              }
              await showModalBottomSheet(
                context: context,
                useSafeArea: true,
                showDragHandle: true,
                builder: (_) => _GlossarySheet(entries: entries),
              );
            },
          ),
          IconButton(
            tooltip: 'Insérer la fiche complète dans les Tâches',
            icon: const Icon(Icons.note_add_outlined),
            onPressed: widget.onInsertIntoNote == null
                ? null
                : () async {
                    final md = NoteMarkdownBuilder.buildCombined(
                      s: s,
                      userDictation: widget.userDictation,
                      // on force la version longue (avec script + timeline + templates)
                      rich: true,
                    );
                    await widget.onInsertIntoNote!(md);
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Fiche enrichie insérée.')),
                      );
                    }
                  },
          ),
        ],
        bottom: TabBar(
          controller: _tab,
          isScrollable: true,
          tabs: const [
            Tab(text: 'Posture'),
            Tab(text: 'Recommandations'),
            Tab(text: 'Risques'),
            Tab(text: 'Timeline'),
            Tab(text: 'Pièces'),
            Tab(text: 'Templates'),
            Tab(text: 'Escalade'),
            Tab(text: 'Checklist'),
            Tab(text: 'Métriques'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tab,
        children: [
            _md(NoteMarkdownBuilder.wrapSection('🧭 Posture recommandée', s.postureConseillee)),
            _md(recoDetaillees),
            _md(risquesMitigation),
            _md(timeline),
            _md(pieces),
            _md(templates),
            _md(escalade),
            _md(checklist),
            _md(metrics),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.spatial_tracking_rounded),
        label: const Text('Script d’entretien'),
        onPressed: () {
          showModalBottomSheet(
            context: context,
            useSafeArea: true,
            isScrollControlled: true,
            showDragHandle: true,
            builder: (_) => DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.85,
              maxChildSize: 0.95,
              minChildSize: 0.5,
              builder: (_, scroll) => SingleChildScrollView(
                controller: scroll,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                  child: _md(script),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
class _GlossarySheet extends StatelessWidget {
  final List<GlossaryEntry> entries;

  const _GlossarySheet({super.key, required this.entries});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Notions & définitions liées à cette réponse',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ListView.separated(
                itemCount: entries.length,
                separatorBuilder: (_, __) => const Divider(height: 16),
                itemBuilder: (_, index) {
                  final e = entries[index];
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              e.terme,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (e.type.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(99),
                                color: Colors.black12,
                              ),
                              child: Text(
                                e.type,
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      if (e.definitionSimple.isNotEmpty)
                        Text(
                          e.definitionSimple,
                          style: const TextStyle(fontSize: 14),
                        ),
                      if (e.exemplePourManager.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          e.exemplePourManager,
                          style: const TextStyle(fontSize: 13, fontStyle: FontStyle.italic),
                        ),
                      ],
                    ],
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