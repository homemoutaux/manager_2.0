// lib/services/firestore_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/task.dart';
import '../models/note.dart';

class FirestoreService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // ===========================================================
  // == Utils internes
  // ===========================================================

  Future<String> _labelForCollection(String collectionId) async {
    if (!RegExp(r'^(?:[1-9]|10)$').hasMatch(collectionId)) {
      return collectionId;
    }
    try {
      final list = await getPages1to10WithLabelsCached();
      final found = list.firstWhere(
        (e) => e['id'] == collectionId,
        orElse: () => {'label': 'Page $collectionId'},
      );
      return (found['label'] ?? 'Page $collectionId').toString();
    } catch (_) {
      return 'Page $collectionId';
    }
  }

  // ===========================================================
  // == 1️⃣ NOTES
  // ===========================================================
  Future<void> addOrUpdateNote(Note note) async {
    final docRef = _db.collection('notes').doc(note.id);
    await docRef.set(note.toMap(), SetOptions(merge: true));
  }

  Stream<QuerySnapshot> getNotesStream() {
    return _db.collection('notes').where('deleted', isEqualTo: false).snapshots();
  }

  Future<Note?> getNoteById(String id) async {
    final doc = await _db.collection('notes').doc(id).get();
    if (doc.exists && doc.data() != null) {
      return Note.fromMap(doc.id, doc.data()!);
    }
    return null;
  }
  Future<void> softDeleteNote(String id) async {
    final docRef = _db.collection('notes').doc(id);
    final snapshot = await docRef.get();
    if (!snapshot.exists) return;

    final data = Map<String, dynamic>.from(snapshot.data()!);
    data['deleted'] = true;
    data['deletedAt'] = Timestamp.now();
    data['archived'] = false;

    data['from'] = 'notes';
    data['fromLabel'] = await _labelForCollection('notes');
    data['sourceId'] = id;

    await _db.collection('trash').add(data);
    await docRef.delete();
  }



  // ===========================================================
  // == 2️⃣ TÂCHES / AGENDA / PRIORITÉS
  // ===========================================================
  Future<void> addTask(Task task) async {
    final data = task.toMap();
    data['archived'] = false;
    data['deleted'] = false;
    data['createdAt'] = Timestamp.now();

    if (task.date != null) {
      await _db.collection('agenda').add(data);
    } else if (task.priority != null && task.priority!.isNotEmpty) {
      await _db.collection('priorities').add(data);
    } else {
      await _db.collection('tasks').add(data);
    }
  }

  Stream<QuerySnapshot> getTasksStream() {

    return _db.collection('tasks').where('deleted', isEqualTo: false).snapshots();
  }

  Future<List<Task>> getAgendaTasks() async {
    final snap = await _db.collection('agenda').where('deleted', isEqualTo: false).get();
    return snap.docs.map((doc) => Task.fromDoc(doc)).toList();
  }

  Future<List<Task>> getTasksByArchivedStatus(bool archived) async {
    final snap = await _db.collection('tasks').where('archived', isEqualTo: archived).get();
    return snap.docs.map((doc) => Task.fromDoc(doc)).toList();
  }

  Future<void> archiveTask(String collection, String id) async {
    final docRef = _db.collection(collection).doc(id);
    final snapshot = await docRef.get();
    if (!snapshot.exists) return;
    final data = snapshot.data()!;
    data['archived'] = true;
    data['archivedAt'] = Timestamp.now();

    data['from'] = collection;
    data['fromLabel'] = await _labelForCollection(collection);
    data['sourceId'] = id;

    await _db.collection('archives').add(data);
    await docRef.delete();
  }

  Future<void> softDeleteTask(String collection, String id) async {
    final docRef = _db.collection(collection).doc(id);
    final snapshot = await docRef.get();
    if (!snapshot.exists) return;
    final data = snapshot.data()!;
    data['deleted'] = true;
    data['deletedAt'] = Timestamp.now();

    data['from'] = collection;
    data['fromLabel'] = await _labelForCollection(collection);
    data['sourceId'] = id;

    await _db.collection('trash').add(data);
    await docRef.delete();
  }

  Future<void> updateTaskDate(String id, DateTime newDate) async {
    await _db.collection('agenda').doc(id).update({
      'date': Timestamp.fromDate(newDate),
    });
  }

  Future<void> purgeOldTrash() async {
    final limit = Timestamp.fromDate(
      DateTime.now().subtract(const Duration(days: 10)),
    );
    final old = await _db.collection('trash').where('deletedAt', isLessThan: limit).get();
    for (var doc in old.docs) {
      await doc.reference.delete();
    }
  }

  Future<void> purgeOldDeleted(String collection) async {
    final limit = Timestamp.fromDate(
      DateTime.now().subtract(const Duration(days: 10)),
    );
    final old = await _db
        .collection(collection)
        .where('deleted', isEqualTo: true)
        .where('deletedAt', isLessThan: limit)
        .get();
    for (var doc in old.docs) {
      await doc.reference.delete();
    }
  }

  // ===========================================================
  
  Stream<QuerySnapshot> getAgendaStream() {
    return _db.collection('agenda').where('deleted', isEqualTo: false).snapshots();
  }

  Stream<QuerySnapshot> getPrioritiesStream() {
    return _db.collection('priorities').where('deleted', isEqualTo: false).snapshots();
  }

  // == 3️⃣ RUBRIQUES / ITEMS
  // ===========================================================
  Future<void> addRubrique(String parentCollection, String title) async {
    await _db.collection(parentCollection).add({
      'title': title,
      'archived': false,
      'deleted': false,
      'createdAt': Timestamp.now(),
    });
  }

  Future<void> renameRubrique({
    required String parentCollection,
    required String rubriqueId,
    required String newTitle,
  }) async {
    await _db.collection(parentCollection).doc(rubriqueId).update({
      'title': newTitle,
    });
  }

  Future<void> updateLabel(String collection, String newLabel) async {
    await _db.collection('labels').doc(collection).set({'label': newLabel});
  }

  Future<String> getLabel(String collection, String defaultLabel) async {
    final snap = await _db.collection('labels').doc(collection).get();
    if (snap.exists && snap.data() != null && snap.data()!['label'] != null) {
      return snap.data()!['label'];
    }
    return defaultLabel;
  }

  Future<void> archiveRubrique(String parentCollection, String rubriqueId) async {
    final docRef = _db.collection(parentCollection).doc(rubriqueId);
    final snapshot = await docRef.get();
    if (!snapshot.exists) return;

    final data = snapshot.data()!;
    data['archived'] = true;
    data['archivedAt'] = Timestamp.now();

    data['from'] = parentCollection;
    data['fromLabel'] = await _labelForCollection(parentCollection);
    data['sourceId'] = rubriqueId;

    await _db.collection('archives').add(data);
    await docRef.delete();
  }

  Future<void> softDeleteRubrique(String parentCollection, String rubriqueId) async {
    final docRef = _db.collection(parentCollection).doc(rubriqueId);
    final snapshot = await docRef.get();
    if (!snapshot.exists) return;

    final data = snapshot.data()!;
    data['deleted'] = true;
    data['deletedAt'] = Timestamp.now();

    data['from'] = parentCollection;
    data['fromLabel'] = await _labelForCollection(parentCollection);
    data['sourceId'] = rubriqueId;

    await _db.collection('trash').add(data);
    await docRef.delete();
  }

  Future<void> deleteRubrique(String parentCollection, String rubriqueId) async {
    final itemsSnap = await _db.collection('$parentCollection/$rubriqueId/items').get();
    for (final doc in itemsSnap.docs) {
      await doc.reference.delete();
    }
    await _db.collection(parentCollection).doc(rubriqueId).delete();
  }

  Future<void> addItemToRubrique({
    required String parentCollection,
    required String rubriqueId,
    required String title,
    required String content,
  }) async {
    await _db.collection('$parentCollection/$rubriqueId/items').add({
      'title': title.isEmpty ? 'Sans titre' : title,
      'content': content,
      'type': 'page',
      'deleted': false,
      'archived': false,
      'createdAt': Timestamp.now(),
    });
  }

  Future<void> updateItemInRubrique({
    required String parentCollection,
    required String rubriqueId,
    required String itemId,
    required String newTitle,
    required String newContent,
  }) async {
    await _db.collection('$parentCollection/$rubriqueId/items').doc(itemId).update({
      'title': newTitle.isEmpty ? 'Sans titre' : newTitle,
      'content': newContent,
    });
  }
  Future<void> softDeleteItemInRubrique({
    required String parentCollection,
    required String rubriqueId,
    required String itemId,
  }) async {
    final docRef = _db.collection('$parentCollection/$rubriqueId/items').doc(itemId);
    final snapshot = await docRef.get();
    if (!snapshot.exists) return;

    final data = Map<String, dynamic>.from(snapshot.data()!);
    data['deleted'] = true;
    data['deletedAt'] = Timestamp.now();
    data['archived'] = false;

    data['from'] = '$parentCollection/$rubriqueId/items';
    data['fromLabel'] = await _labelForCollection(parentCollection);
    data['sourceCollection'] = parentCollection;
    data['sourceRubriqueId'] = rubriqueId;
    data['sourceId'] = itemId;

    await _db.collection('trash').add(data);
    await docRef.delete();
  }

Future<void> archiveItemInRubrique({
    required String parentCollection,
    required String rubriqueId,
    required String itemId,
  }) async {
    final docRef = _db.collection('$parentCollection/$rubriqueId/items').doc(itemId);
    final snapshot = await docRef.get();
    if (!snapshot.exists) return;

    final data = snapshot.data()!;
    data['archived'] = true;
    data['archivedAt'] = Timestamp.now();

    data['from'] = '$parentCollection/$rubriqueId/items';
    data['fromLabel'] = await _labelForCollection(parentCollection);
    data['sourceCollection'] = parentCollection;
    data['sourceRubriqueId'] = rubriqueId;
    data['sourceId'] = itemId;

    await _db.collection('archives').add(data);
    await docRef.delete();
  }

  Future<void> moveRubriqueTree({
    required String sourceCollection,
    required String sourceRubriqueId,
    required String targetCollection,
    required String targetRubriqueId,
    String? newTitle,
  }) async {
    final sourceRef = _db.collection(sourceCollection).doc(sourceRubriqueId);
    final sourceSnap = await sourceRef.get();
    if (!sourceSnap.exists) {
      throw Exception('Rubrique source introuvable');
    }

    final sourceData = sourceSnap.data()!;
    final sourceTitle = (sourceData['title'] as String?) ?? 'Sans titre';

    final targetItemsCol = _db.collection('$targetCollection/$targetRubriqueId/items');

    final pageRef = await targetItemsCol.add({
      'title': (newTitle != null && newTitle.trim().isNotEmpty) ? newTitle.trim() : sourceTitle,
      'content': '',
      'type': 'page',
      'deleted': false,
      'archived': false,
      'createdAt': Timestamp.now(),
      'movedFromRubrique': sourceRubriqueId,
    });

    final srcItemsSnap = await _db.collection('$sourceCollection/$sourceRubriqueId/items').get();

    if (srcItemsSnap.docs.isNotEmpty) {
      final batch = _db.batch();
      for (final d in srcItemsSnap.docs) {
        final data = d.data();
        data['deleted'] = false;
        data['archived'] = false;
        data['movedFromRubrique'] = sourceRubriqueId;
        data['movedUnderPageId'] = pageRef.id;
        data['parentPageId'] = pageRef.id;
        data['movedAt'] = Timestamp.now();

        final newDocRef = targetItemsCol.doc();
        batch.set(newDocRef, data, SetOptions(merge: true));
      }
      await batch.commit();
    }

    final srcItemsSnap2 = await _db.collection('$sourceCollection/$sourceRubriqueId/items').get();
    if (srcItemsSnap2.docs.isNotEmpty) {
      final delBatch = _db.batch();
      for (final d in srcItemsSnap2.docs) {
        delBatch.delete(d.reference);
      }
      await delBatch.commit();
    }

    await sourceRef.delete();
  }

  Future<void> moveRubrique({
    required String fromCollection,
    required String rubriqueId,
    required String toCollection,
    String? toRubriqueId,
    String? newTitle,
  }) async {
    final srcRubRef = _db.collection(fromCollection).doc(rubriqueId);
    final srcRubSnap = await srcRubRef.get();
    if (!srcRubSnap.exists) {
      throw Exception('Rubrique source introuvable.');
    }
    final srcRubData = Map<String, dynamic>.from(srcRubSnap.data()!);
    final srcTitle = (srcRubData['title'] as String?) ?? 'Sans titre';

    late final DocumentReference<Map<String, dynamic>> dstRubRef;
    if (toRubriqueId != null && toRubriqueId.isNotEmpty) {
      dstRubRef = _db.collection(toCollection).doc(toRubriqueId);
      final dstSnap = await dstRubRef.get();
      if (!dstSnap.exists) {
        throw Exception('Rubrique destination introuvable.');
      }
    } else {
      final newRubData = <String, dynamic>{
        'title': (newTitle != null && newTitle.trim().isNotEmpty) ? newTitle.trim() : srcTitle,
        'archived': false,
        'deleted': false,
        'createdAt': Timestamp.now(),
        'movedFrom': {
          'collection': fromCollection,
          'rubriqueId': rubriqueId,
          'at': Timestamp.now(),
        },
      };
      dstRubRef = _db.collection(toCollection).doc();
      await dstRubRef.set(newRubData, SetOptions(merge: true));
    }

    final srcItemsSnap = await _db.collection('$fromCollection/$rubriqueId/items').get();
    if (srcItemsSnap.docs.isNotEmpty) {
      final batch = _db.batch();
      for (final it in srcItemsSnap.docs) {
        final data = Map<String, dynamic>.from(it.data());
        data['deleted'] = false;
        data['archived'] = false;
        data['movedFromRubrique'] = rubriqueId;
        data['movedAt'] = Timestamp.now();
        data.remove('parentPageId');
        data.remove('movedUnderPageId');

        final dstItemRef = dstRubRef.collection('items').doc();
        batch.set(dstItemRef, data, SetOptions(merge: true));
        batch.delete(it.reference);
      }
      await batch.commit();
    }

    await srcRubRef.delete();
  }

  Future<void> moveItemBetweenRubriques({
    required String sourceCollection,
    required String sourceRubriqueId,
    required String itemId,
    required String targetCollection,
    required String targetRubriqueId,
    String? targetPageId,
  }) async {
    final srcRef = _db.collection('$sourceCollection/$sourceRubriqueId/items').doc(itemId);
    final snap = await srcRef.get();
    if (!snap.exists) return;
    final data = Map<String, dynamic>.from(snap.data()!);
    data['deleted'] = false;
    data['archived'] = false;
    data['movedFromRubrique'] = sourceRubriqueId;
    data['movedToRubrique'] = targetRubriqueId;
    data['movedAt'] = Timestamp.now();

    if (targetPageId != null && targetPageId.isNotEmpty) {
      data['parentPageId'] = targetPageId;
      data['movedUnderPageId'] = targetPageId;
    } else {
      data.remove('parentPageId');
      data.remove('movedUnderPageId');
    }

    await _db.collection('$targetCollection/$targetRubriqueId/items').add(data);
    await srcRef.delete();
  }

  Future<void> moveRubriqueTreeToExistingPage({
    required String sourceCollection,
    required String sourceRubriqueId,
    required String targetCollection,
    required String targetRubriqueId,
    required String targetPageId,
  }) async {
    final sourceRef = _db.collection(sourceCollection).doc(sourceRubriqueId);
    final sourceSnap = await sourceRef.get();
    if (!sourceSnap.exists) return;

    final srcItemsSnap = await _db.collection('$sourceCollection/$sourceRubriqueId/items').get();
    if (srcItemsSnap.docs.isNotEmpty) {
      final batch = _db.batch();
      for (final d in srcItemsSnap.docs) {
        final m = Map<String, dynamic>.from(d.data());
        m['deleted'] = false;
        m['archived'] = false;
        m['movedFromRubrique'] = sourceRubriqueId;
        m['movedUnderPageId'] = targetPageId;
        m['parentPageId'] = targetPageId;
        m['movedAt'] = Timestamp.now();

        final newDocRef = _db.collection('$targetCollection/$targetRubriqueId/items').doc();
        batch.set(newDocRef, m, SetOptions(merge: true));
      }
      await batch.commit();
    }

    final itemsSnap = await _db.collection('$sourceCollection/$sourceRubriqueId/items').get();
    for (final d in itemsSnap.docs) {
      await d.reference.delete();
    }
    await sourceRef.delete();
  }

  // ===========================================================
  // == 4️⃣ ARCHIVAGE BLOC NOTE
  // ===========================================================
  Future<void> appendToBlocNoteArchive(String content) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    await _db.collection('bloc_note_archives').add({
      'content': content,
      'archivedAt': Timestamp.now(),
      'userId': user.uid,
    });
  }

  // ===========================================================
  // == 5️⃣ OUTILS
  // ===========================================================
  Future<Map<String, String>> fetchAllLabels() async {
    final snap = await _db.collection('labels').get();
    final map = <String, String>{};
    for (final d in snap.docs) {
      final data = d.data();
      final lbl = (data['label'] ?? '').toString();
      if (lbl.isNotEmpty) map[d.id] = lbl;
    }
    return map;
  }

  Future<List<QueryDocumentSnapshot>> listRubriques(String collectionName) async {
    final q = await _db
        .collection(collectionName)
        .where('deleted', isEqualTo: false)
        .where('archived', isEqualTo: false)
        .orderBy('createdAt', descending: false)
        .get();
    return q.docs;
  }

  Future<String> createRubriqueIfAbsent(String collectionName, String title) async {
    final q = await _db
        .collection(collectionName)
        .where('title', isEqualTo: title)
        .limit(1)
        .get();
    if (q.docs.isNotEmpty) return q.docs.first.id;

    final ref = await _db.collection(collectionName).add({
      'title': title,
      'archived': false,
      'deleted': false,
      'createdAt': Timestamp.now(),
    });
    return ref.id;
  }

  Future<void> moveArchiveNoteToRubrique({
    required String archiveDocId,
    required String destCollection,
    required String destRubriqueId,
    DateTime? archivedAt,
  }) async {
    final archiveRef = _db.collection('bloc_note_archives').doc(archiveDocId);
    final snap = await archiveRef.get();
    if (!snap.exists) return;
    final data = snap.data() as Map<String, dynamic>;

    final String content = (data['content'] ?? '').toString();
    final firstLine = content.split('\n').first.trim();
    final String title = firstLine.isEmpty
        ? 'Sans titre'
        : (firstLine.length > 60 ? '${firstLine.substring(0, 60)}…' : firstLine);

    await _db.collection('$destCollection/$destRubriqueId/items').add({
      'title': title,
      'content': content,
      'type': 'page',
      'deleted': false,
      'archived': false,
      'createdAt': Timestamp.now(),
      'source': 'bloc_note_archives',
      'sourceArchivedAt': archivedAt != null ? Timestamp.fromDate(archivedAt) : data['archivedAt'],
    });

    await archiveRef.delete();
  }

  Future<String> createRubrique(String collection, String title) async {
    final ref = await _db.collection(collection).add({
      'title': title,
      'deleted': false,
      'archived': false,
      'createdAt': Timestamp.now(),
    });
    return ref.id;
  }

  Future<void> restoreFromTrash(String trashDocId) async {
    final trashRef = _db.collection('trash').doc(trashDocId);
    final snap = await trashRef.get();
    if (!snap.exists) return;
    final data = Map<String, dynamic>.from(snap.data()!);

    String? from = data['from'] as String?;
    // rétro-compat: certains anciens payloads avaient 'source' au lieu de 'from'
    if ((from == null || from.isEmpty) && (data['source'] == 'bloc_note_archives')) {
      from = 'bloc_note_archives';
    }
    if (from == null || from.isEmpty) {
      await trashRef.delete();
      return;
    }

    // important : garantir les flags pour passer les filtres de l'UI
    final bool goesToArchive = from == 'bloc_note_archives' || from == 'archives' || (from?.startsWith('archives/') ?? false);
    data['archived'] = goesToArchive ? true : false;
    data['deleted'] = false;
    data.remove('from');
    data.remove('fromLabel');
    data.remove('deletedAt');

    final sourceId = (data['sourceId'] as String?) ?? '';

    if (from.contains('/items')) {
      final sourceRubriqueId = data['sourceRubriqueId'] as String?;
      final sourceCollection = data['sourceCollection'] as String?;
      if (sourceRubriqueId == null || sourceCollection == null) {
        await trashRef.delete();
        return;
      }
      data.remove('sourceRubriqueId');
      data.remove('sourceCollection');

      final destRef = sourceId.isNotEmpty
          ? _db.collection('$sourceCollection/$sourceRubriqueId/items').doc(sourceId)
          : _db.collection('$sourceCollection/$sourceRubriqueId/items').doc();

      await destRef.set(data, SetOptions(merge: true));
    } else {
      final collection = from;
      if (collection.isEmpty) {
        await trashRef.delete();
        return;
      }
      final destRef = sourceId.isNotEmpty
          ? _db.collection(collection).doc(sourceId)
          : _db.collection(collection).doc();
      await destRef.set(data, SetOptions(merge: true));
    }

    await trashRef.delete();
  }

  /// ✅ Restaure un document depuis 'archives' (tolérant) **et remet archived=false / deleted=false**
  Future<void> restoreFromArchives(String archiveDocId) async {
    final archRef = _db.collection('archives').doc(archiveDocId);
    final snap = await archRef.get();
    if (!snap.exists) return;

    final data = Map<String, dynamic>.from(snap.data()!);

    // 1) Déterminer la destination
    String? from = (data['from'] as String?)?.trim();
    final String? sourceCollection = (data['sourceCollection'] as String?)?.trim();
    final String? sourceRubriqueId = (data['sourceRubriqueId'] as String?)?.trim();
    final String? sourceId = (data['sourceId'] as String?)?.trim();

    final bool looksLikeItem = sourceCollection != null && sourceCollection.isNotEmpty
        && sourceRubriqueId != null && sourceRubriqueId.isNotEmpty;

    if ((from == null || from.isEmpty) && looksLikeItem) {
      from = '$sourceCollection/$sourceRubriqueId/items';
    }
    from ??= 'tasks'; // fallback raisonnable

    // 2) Nettoyage + FLAGS POUR LES FILTRES UI
    data['archived'] = false;
    data['deleted'] = false;
    data.remove('from');
    data.remove('fromLabel');
    data.remove('archivedAt');

    // 3) Restaurer au bon endroit
    if (looksLikeItem) {
      data.remove('sourceCollection');
      data.remove('sourceRubriqueId');

      final destCol = '$sourceCollection/$sourceRubriqueId/items';
      final destRef = (sourceId != null && sourceId.isNotEmpty)
          ? _db.collection(destCol).doc(sourceId)
          : _db.collection(destCol).doc();
      await destRef.set(data, SetOptions(merge: true));
    } else {
      final destRef = (sourceId != null && sourceId.isNotEmpty)
          ? _db.collection(from).doc(sourceId)
          : _db.collection(from).doc();
      await destRef.set(data, SetOptions(merge: true));
    }

    // 4) Supprimer l'entrée d'archive
    await archRef.delete();
  }

  /// Archives -> Trash en conservant provenance lisible
  Future<void> moveArchiveEntryToTrash(String archiveDocId) async {
    final archRef = _db.collection('archives').doc(archiveDocId);
    final snap = await archRef.get();
    if (!snap.exists) return;

    final data = Map<String, dynamic>.from(snap.data()!);
    data['deleted'] = true;
    data['deletedAt'] = Timestamp.now();

    String? from = (data['from'] as String?)?.trim();
    final String? sourceCollection = (data['sourceCollection'] as String?)?.trim();

    if (from == null || from.isEmpty) {
      if (sourceCollection != null && sourceCollection.isNotEmpty) {
        data['from'] = sourceCollection;
        data['fromLabel'] = await _labelForCollection(sourceCollection);
      } else {
        data['from'] = 'archives';
        data['fromLabel'] = 'Archives';
      }
    } else {
      data['fromLabel'] = data['fromLabel'] ?? await _labelForCollection(from);
    }

    await _db.collection('trash').add(data);
    await archRef.delete();
  }

  Future<List<Map<String, String>>> listRubriquesMaps(String collection) async {
    final qs = await _db.collection(collection)
        .where('deleted', isEqualTo: false)
        .where('archived', isEqualTo: false)
        .orderBy('createdAt', descending: true)
        .get();
    return qs.docs.map((d) {
      final m = d.data();
      return {'id': d.id, 'title': (m['title'] as String?) ?? 'Sans titre'};
    }).toList();
  }

  Future<List<Map<String, String>>> listSubfolders(String collection, String rubriqueId) async {
    final qs = await _db.collection('$collection/$rubriqueId/items')
        .where('type', isEqualTo: 'page')
        .where('deleted', isEqualTo: false)
        .where('archived', isEqualTo: false)
        .orderBy('createdAt', descending: true)
        .limit(500)
        .get();
    return qs.docs.map((d) {
      final m = d.data();
      return {'id': d.id, 'title': (m['title'] as String?) ?? 'Sans titre'};
    }).toList();
  }

  Future<String> createSubfolder(String collection, String rubriqueId, String title) async {
    final ref = await _db.collection('$collection/$rubriqueId/items').add({
      'title': title,
      'content': '',
      'type': 'page',
      'deleted': false,
      'archived': false,
      'createdAt': Timestamp.now(),
    });
    return ref.id;
  }

  // ===========================================================
  // == 6️⃣ PROTECTION ENTITÉ
  // ===========================================================
  Future<void> setRubriqueLockMode({
    required String collection,
    required String rubriqueId,
    required String mode,
  }) async {
    await _db.collection(collection).doc(rubriqueId).set({
      'lockMode': (mode == 'biometric' || mode == 'pin') ? mode : 'none',
    }, SetOptions(merge: true));
  }

  Future<void> setItemLockMode({
    required String collection,
    required String rubriqueId,
    required String itemId,
    required String mode,
  }) async {
    await _db.collection('$collection/$rubriqueId/items').doc(itemId).set({
      'lockMode': (mode == 'biometric' || mode == 'pin' || mode == 'inherit') ? mode : 'inherit',
    }, SetOptions(merge: true));
  }

  Future<String> effectiveItemLockMode({
    required String collection,
    required String rubriqueId,
    required String itemId,
  }) async {
    final item = await _db.collection('$collection/$rubriqueId/items').doc(itemId).get();
    final rub = await _db.collection(collection).doc(rubriqueId).get();
    final im = (item.data()?['lockMode'] as String?) ?? 'inherit';
    if (im == 'biometric' || im == 'pin') return im;
    final rm = (rub.data()?['lockMode'] as String?) ?? 'none';
    return (rm == 'biometric' || rm == 'pin') ? rm : 'none';
  }

  // ===========================================================
  // == 7️⃣ EXPORT MARKDOWN
  // ===========================================================
  Future<String> exportRubriqueAsMarkdown({
    required String collection,
    required String rubriqueId,
  }) async {
    final rub = await _db.collection(collection).doc(rubriqueId).get();
    final title = (rub.data()?['title'] as String?) ?? 'Sans titre';

    final items = await _db.collection('$collection/$rubriqueId/items')
        .where('deleted', isEqualTo: false)
        .where('archived', isEqualTo: false)
        .orderBy('createdAt', descending: false)
        .get();

    final buf = StringBuffer();
    buf.writeln('# $title');
    buf.writeln();
    for (final d in items.docs) {
      final m = d.data();
      final t = (m['title'] as String?) ?? 'Sans titre';
      final c = (m['content'] as String?) ?? '';
      buf.writeln('## $t');
      buf.writeln();
      buf.writeln(c);
      buf.writeln();
      buf.writeln('---');
      buf.writeln();
    }
    return buf.toString();
  }

  Future<String> exportItemAsMarkdown({
    required String title,
    required String content,
  }) async {
    final buf = StringBuffer();
    buf.writeln('# $title');
    buf.writeln();
    buf.writeln(content);
    buf.writeln();
    return buf.toString();
  }

  // ===========================================================
  // == 🔟 LABELS 1→10 (ROBUSTE + CACHE)
  // ===========================================================
  Future<List<Map<String, String>>> getPages1to10WithLabelsCached() async {
    final prefs = await SharedPreferences.getInstance();

    final out = List.generate(10, (i) {
      final idx = i + 1;
      final cached = prefs.getString('label_$idx');
      return {
        'id': '$idx',
        'label': (cached != null && cached.trim().isNotEmpty) ? cached.trim() : 'Page $idx',
      };
    });

    final merged = await _fetchAllLabelsNormalized();
    for (int i = 1; i <= 10; i++) {
      final lbl = merged[i];
      if (lbl != null && lbl.trim().isNotEmpty) {
        out[i - 1]['label'] = lbl.trim();
        await prefs.setString('label_$i', lbl.trim());
      }
    }

    return out;
  }

  Future<List<Map<String, String>>> fixedPages1to10WithLabels() async {
    return getPages1to10WithLabelsCached();
  }

  Future<Map<int, String>> _fetchAllLabelsNormalized() async {
    final labelsCol = _db.collection('labels');

    final Map<String, Map<String, dynamic>> docs = {};
    Future<void> _fill(GetOptions opts) async {
      try {
        final snap = await labelsCol.get(opts);
        for (final d in snap.docs) {
          docs[d.id] = d.data();
        }
      } catch (_) {}
    }
    await _fill(const GetOptions(source: Source.cache));
    await _fill(const GetOptions(source: Source.server));

    final regexes = <RegExp>[
      RegExp(r'^0?([1-9]|10)$', caseSensitive: false),
      RegExp(r'^page[_-]?([1-9]|10)$', caseSensitive: false),
      RegExp(r'^p([1-9]|10)$', caseSensitive: false),
      RegExp(r'^(folder|dossier)[_-]?([1-9]|10)$', caseSensitive: false),
      RegExp(r'^home[_-]?([1-9]|10)$', caseSensitive: false),
    ];

    int? _idxFromId(String id) {
      for (final r in regexes) {
        final m = r.firstMatch(id);
        if (m != null) {
          // si 2 groupes (ex: dossier_7), on prend le dernier groupe; sinon le 1er
          final g = (m.groupCount >= 2) ? m.group(m.groupCount) : m.group(1);
          final n = int.tryParse(g ?? '');
          if (n != null && n >= 1 && n <= 10) return n;
        }
      }
      return null;
    }

    String _pickLabel(Map<String, dynamic>? data) {
      if (data == null) return '';
      final raw = data['label'] ?? data['name'] ?? data['title'];
      final s = (raw == null) ? '' : raw.toString().trim();
      return s;
    }

    final Map<int, String> idxToLabel = {};

    docs.forEach((id, data) {
      final i = _idxFromId(id);
      if (i != null && !idxToLabel.containsKey(i)) {
        final lbl = _pickLabel(data);
        if (lbl.isNotEmpty) idxToLabel[i] = lbl;
      }
    });

    docs.forEach((_, data) {
      final dyn = data['index'];
      final i = (dyn is int) ? dyn : int.tryParse('${dyn ?? ''}');
      if (i != null && i >= 1 && i <= 10 && !idxToLabel.containsKey(i)) {
        final lbl = _pickLabel(data);
        if (lbl.isNotEmpty) idxToLabel[i] = lbl;
      }
    });

    return idxToLabel;
  }
}
