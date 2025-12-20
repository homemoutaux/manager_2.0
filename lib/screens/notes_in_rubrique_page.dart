import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/firestore_service.dart';
import 'note_edit_screen.dart';
import 'note_read_screen.dart';

class NotesInRubriquePage extends StatelessWidget {
  final String collectionName;
  final String rubriqueId;
  final String rubriqueTitle;

  const NotesInRubriquePage({
    super.key,
    required this.collectionName,
    required this.rubriqueId,
    required this.rubriqueTitle,
  });

  @override
  Widget build(BuildContext context) {
    final _service = FirestoreService();

    void _addNote() {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => NoteEditScreen(
            onSave: (t, c) async {
              await _service.addNoteToRubrique(collectionName, rubriqueId, t, c);
            },
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.indigo.shade900,
      appBar: AppBar(
        backgroundColor: Colors.indigo.shade700,
        title: Text(rubriqueTitle, style: const TextStyle(color: Colors.white)),
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: _service.getNotesStream(collectionName, rubriqueId),
        builder: (_, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final docs = snapshot.data!.docs;
          if (docs.isEmpty) {
            return const Center(
              child: Text(
                'Aucune note',
                style: TextStyle(color: Colors.white),
              ),
            );
          }

          return ListView(
            children: docs.map((d) {
              final data = d.data() as Map<String, dynamic>;
              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                color: Colors.white,
                child: ListTile(
                  title: Text(data['title'] ?? '', style: const TextStyle(color: Colors.black)),
                  subtitle: Text(
                    (data['content'] ?? '').length > 50
                        ? '${data['content'].substring(0, 50)}...'
                        : data['content'] ?? '',
                    style: const TextStyle(color: Colors.black54),
                  ),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => NoteReadScreen(
                        title: data['title'] ?? '',
                        content: data['content'] ?? '',
                        onEdit: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => NoteEditScreen(
                                initialTitle: data['title'],
                                initialContent: data['content'],
                                onSave: (newTitle, newContent) async {
                                  await _service.updateNoteInRubrique(
                                    collectionName,
                                    rubriqueId,
                                    d.id,
                                    newTitle,
                                    newContent,
                                  );
                                },
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete, color: Colors.red),
                    onPressed: () async {
                      await _service.deleteNoteInRubrique(collectionName, rubriqueId, d.id);
                    },
                  ),
                ),
              );
            }).toList(),
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: Colors.indigo.shade700,
        onPressed: _addNote,
        child: const Icon(Icons.add, color: Colors.white),
      ),
    );
  }
}