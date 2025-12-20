import 'package:flutter/material.dart';
import 'package:flutter_linkify/flutter_linkify.dart';
import 'package:url_launcher/url_launcher.dart';
import 'note_edit_screen.dart';
import '../services/glossary_resolver.dart';

class NoteReadScreen extends StatelessWidget {
  final String title;
  final String content;
  final Future<void> Function(String, String) onEdit;
  final Color baseColor;

  const NoteReadScreen({
    super.key,
    required this.title,
    required this.content,
    required this.onEdit,
    required this.baseColor,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
      actions: [
        IconButton(
          tooltip: 'Voir les définitions liées',
          icon: const Icon(Icons.settings_outlined),
          onPressed: () async {
            final entries = await GlossaryResolver.instance.entriesForText(content);
            if (!context.mounted) return;
            if (entries.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Aucune définition spécifique trouvée pour cette note.')),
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
      ],
        backgroundColor: baseColor,
        centerTitle: true,
        title: Text(
          title,
          style: const TextStyle(
            fontSize: 24,                    // ⬆️
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              baseColor.withOpacity(0.8),
              baseColor.withOpacity(0.4),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        padding: const EdgeInsets.all(16),
        child: SingleChildScrollView(
          child: Linkify(
            onOpen: (link) async {
              final url = Uri.parse(link.url);
              if (await canLaunchUrl(url)) {
                await launchUrl(url, mode: LaunchMode.externalApplication);
              }
            },
            text: content,
            options: const LinkifyOptions(humanize: false),
            style: const TextStyle(
              fontSize: 20,                  // ⬆️
              height: 1.45,
              color: Colors.white,
            ),
            linkStyle: const TextStyle(
              fontSize: 20,                  // ⬆️
              color: Colors.lightBlueAccent,
              decoration: TextDecoration.underline,
            ),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: baseColor,
        child: const Icon(Icons.edit, color: Colors.white),
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => NoteEditScreen(
                initialTitle: title,
                initialContent: content,
                onSave: onEdit,
                baseColor: baseColor,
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
              'Notions & définitions liées à cette note',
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