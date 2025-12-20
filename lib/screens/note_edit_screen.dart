import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../models/note.dart';
import '../services/firestore_service.dart';

class NoteEditScreen extends StatefulWidget {
  final String? initialTitle;
  final String? initialContent;
  final String? noteId;
  final Future<void> Function(String, String) onSave;
  final Color baseColor;

  const NoteEditScreen({
    super.key,
    this.initialTitle,
    this.initialContent,
    this.noteId,
    required this.onSave,
    required this.baseColor,
  });

  @override
  State<NoteEditScreen> createState() => _NoteEditScreenState();
}

class _NoteEditScreenState extends State<NoteEditScreen> {
  late TextEditingController _titleController;
  late TextEditingController _contentController;
  late String _noteId;
  final FirestoreService _firestoreService = FirestoreService();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _noteId = widget.noteId ?? const Uuid().v4();
    _titleController = TextEditingController(text: widget.initialTitle ?? '');
    _contentController = TextEditingController(text: widget.initialContent ?? '');

    _titleController.addListener(_autoSave);
    _contentController.addListener(_autoSave);
  }

  void _autoSave() async {
    if (_saving) return;
    _saving = true;
    final title = _titleController.text.trim();
    final content = _contentController.text.trim();
    if (title.isEmpty && content.isEmpty) {
      _saving = false;
      return;
    }
    final note = Note(
      id: _noteId,
      title: title,
      content: content,
      deleted: false,
    );
    await _firestoreService.addOrUpdateNote(note);
    _saving = false;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: widget.baseColor,
        centerTitle: true,
        title: const Text(
          'Nouvelle entrée',
          style: TextStyle(
            fontSize: 24,                 // ⬆️
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              widget.baseColor.withOpacity(0.8),
              widget.baseColor.withOpacity(0.4),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: _titleController,
              style: const TextStyle(fontSize: 20), // ⬆️
              decoration: const InputDecoration(
                labelText: 'Titre (optionnel)',
                labelStyle: TextStyle(fontSize: 16),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: TextField(
                controller: _contentController,
                style: const TextStyle(fontSize: 20, height: 1.4), // ⬆️
                decoration: const InputDecoration(
                  labelText: 'Contenu libre',
                  labelStyle: TextStyle(fontSize: 16),
                  border: OutlineInputBorder(),
                  alignLabelWithHint: true,
                ),
                maxLines: null,
                expands: true,
                keyboardType: TextInputType.multiline,
                textAlignVertical: TextAlignVertical.top,
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: widget.baseColor,
        onPressed: () async {
          await widget.onSave(
            _titleController.text.trim(),
            _contentController.text.trim(),
          );
          if (context.mounted) Navigator.pop(context);
        },
        label: const Text('Sauvegarder', style: TextStyle(color: Colors.white, fontSize: 16)),
        icon: const Icon(Icons.save, color: Colors.white),
      ),
    );
  }
}