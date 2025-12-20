// lib/services/firestore_notes_ext.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'firestore_service.dart';

extension NotesOps on FirestoreService {
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  /// Crée une note générique (pour tasks / bloc_note / etc.)
  Future<String> createNote({
    required String title,
    required String content,
    String? originalText,
    String collection = 'bloc_note',
  }) async {
    final doc = await _db.collection(collection).add({
      'title': title,
      'content': content,
      'originalText': originalText ?? '',
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    return doc.id;
  }

  /// Déplacement générique entre collections (copie + delete source)
  Future<void> _moveBetweenCollections({
    required String from,
    required String to,
    required String docId,
  }) async {
    final fromRef = _db.collection(from).doc(docId);
    final snap = await fromRef.get();
    if (!snap.exists) return;

    final data = Map<String, dynamic>.from(snap.data() as Map<String, dynamic>);
    data['movedAt'] = FieldValue.serverTimestamp();
    data['updatedAt'] = FieldValue.serverTimestamp();

    await _db.collection(to).add(data);
    await fromRef.delete();
  }

  Future<void> moveNoteToArchive(String docId, {required String from}) async {
    await _moveBetweenCollections(from: from, to: 'bloc_note_archives', docId: docId);
  }

  Future<void> restoreNoteFromArchive(String docId) async {
    await _moveBetweenCollections(from: 'bloc_note_archives', to: 'bloc_note', docId: docId);
  }

  Future<void> moveNoteToTrash(String docId, {required String from}) async {
    await _moveBetweenCollections(from: from, to: 'trash', docId: docId);
  }

  Future<void> restoreNoteFromTrash(String docId, {String to = 'bloc_note'}) async {
    await _moveBetweenCollections(from: 'trash', to: to, docId: docId);
  }

  /// Déplacement vers un dossier racine (1..10) ou autre collection
  Future<void> moveNoteToFolder({
    required String noteId,
    required String from,
    required String folderCollection,
    String? rubriqueId,
    String? forcedTitle,
  }) async {
    final fromRef = _db.collection(from).doc(noteId);
    final snap = await fromRef.get();
    if (!snap.exists) return;

    final data = Map<String, dynamic>.from(snap.data() as Map<String, dynamic>);
    data['movedAt'] = FieldValue.serverTimestamp();
    data['updatedAt'] = FieldValue.serverTimestamp();
    if (forcedTitle != null && forcedTitle.trim().isNotEmpty) {
      data['title'] = forcedTitle.trim();
    }
    if (rubriqueId != null && rubriqueId.isNotEmpty) {
      data['rubriqueId'] = rubriqueId;
    }

    await _db.collection(folderCollection).add(data);
    await fromRef.delete();
  }

  /// (Optionnel) suppression définitive depuis la corbeille
  Future<void> hardDeleteFromTrash(String docId) async {
    await _db.collection('trash').doc(docId).delete();
  }
}
