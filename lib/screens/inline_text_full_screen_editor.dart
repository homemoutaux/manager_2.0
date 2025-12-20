import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

/// Éditeur plein écran pour les textes “inline” (type bloc de texte libre)
class InlineTextFullScreenEditor extends StatefulWidget {
  final DocumentReference docRef;
  final Color baseColor;
  final VoidCallback onArchive;
  final VoidCallback onDelete;
  final VoidCallback onConvertToFolder;

  const InlineTextFullScreenEditor({
    super.key,
    required this.docRef,
    required this.baseColor,
    required this.onArchive,
    required this.onDelete,
    required this.onConvertToFolder,
  });

  @override
  State<InlineTextFullScreenEditor> createState() =>
      _InlineTextFullScreenEditorState();
}

class _InlineTextFullScreenEditorState
    extends State<InlineTextFullScreenEditor> {
  late TextEditingController _controller;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
    _loadContent();
  }

  Future<void> _loadContent() async {
    final snap = await widget.docRef.get();
    final data = snap.data() as Map<String, dynamic>?;
    _controller.text = data?['content'] ?? '';
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    await widget.docRef.update({'content': _controller.text});
    setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: widget.baseColor,
        title: const Text('Texte libre'),
        actions: [
          IconButton(
            icon: const Icon(Icons.save),
            onPressed: _saving ? null : _save,
          ),
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'archive') widget.onArchive();
              if (v == 'delete') widget.onDelete();
              if (v == 'convert') widget.onConvertToFolder();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'archive', child: Text('Archiver')),
              PopupMenuItem(value: 'delete', child: Text('Supprimer')),
              PopupMenuItem(value: 'convert', child: Text('Convertir en dossier')),
            ],
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: TextField(
          controller: _controller,
          maxLines: null,
          decoration: const InputDecoration(border: InputBorder.none),
          style: const TextStyle(fontSize: 18),
        ),
      ),
    );
  }
}
