// lib/services/local_backup_service.dart
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'firestore_service.dart';

/// Service de sauvegarde / restauration locale pour Manager 2.0
///
/// - Sauvegarde manuelle : JSON dans un dossier choisi (via SettingsScreen)
/// - Sauvegarde auto : 1 fois / jour, dans un dossier interne de l’app
/// - Contenu :
///   - labels des pages 1..10
///   - structure des pages 1..10 (rubriques + items)
///   - collections Firestore utiles (agenda, priorities, tasks, archives, trash…)
///
/// ⚠ Restauration :
/// - “Merge” les données (set sur les documents existants / nouveaux)
/// - Ne supprime pas les anciens documents.
class LocalBackupService {
  LocalBackupService();

  static const String appName = 'Manager 2.0';
  static const int backupVersion = 1;

  /// Clés SharedPreferences pour l’auto-sauvegarde
  static const String _kLastAutoBackupDateKey = 'manager_last_auto_backup_date';
  static const String _kLastAutoBackupPathKey = 'manager_last_auto_backup_path';

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Liste des collections Firestore à inclure dans la partie `collections`
  ///
  /// Utilisée aussi par `maintenance_fix_screen.dart`.
  static List<String> allCollections() {
    return const [
      // Pages 1..10
      '1',
      '2',
      '3',
      '4',
      '5',
      '6',
      '7',
      '8',
      '9',
      '10',

      // Manager 2.0
      'agenda',
      'priorities',
      'tasks',
      'archives',
      'trash',
      'bloc_note',
      'bloc_note_archives',

      // Collections héritées de l’ancienne app (si elles existent, on les sauvegarde aussi)
      'work',
      'notes',
      'shopping',
      'home_travel',
      'family',
      'business_cards',
      'passwords',
    ];
  }

  // ---------------------------------------------------------------------------
  // PUBLIC : SAUVEGARDE MANUELLE
  // ---------------------------------------------------------------------------

  /// Sauvegarde manuelle.
  ///
  /// - [backupMessage] : texte libre stocké dans le JSON (champ "note").
  /// - [directoryPath] : dossier de destination. S'il est null, on utilise
  ///   un dossier interne : `<documentsDir>/manager_backups_manual/`.
  ///
  /// Retourne le **chemin complet du fichier créé**.
  Future<String?> exportManualBackup(
    String backupMessage, {
    String? directoryPath,
  }) async {
    final payload = await _buildBackupPayload(
      note: backupMessage.trim().isEmpty ? null : backupMessage.trim(),
    );

    final encoded = const JsonEncoder.withIndent('  ').convert(payload);

    // Déterminer le dossier cible
    String targetDir = directoryPath ?? '';
    if (targetDir.isEmpty) {
      final dir = await getApplicationDocumentsDirectory();
      targetDir = p.join(dir.path, 'manager_backups_manual');
      final d = Directory(targetDir);
      if (!await d.exists()) {
        await d.create(recursive: true);
      }
    }

    final now = DateTime.now();
    final ts = now.toIso8601String().replaceAll(':', '-');
    final fileName = 'manager_backup_$ts.json';
    final filePath = p.join(targetDir, fileName);

    final file = File(filePath);
    await file.writeAsString(encoded, encoding: const Utf8Codec());

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kLastAutoBackupPathKey, filePath);

    return filePath;
  }

  // ---------------------------------------------------------------------------
  // PUBLIC : SAUVEGARDE AUTO (1 FOIS PAR JOUR)
  // ---------------------------------------------------------------------------

  /// À appeler au démarrage de l’app (par ex. dans `HomeScreen.initState`).
  ///
  /// - Si aucune sauvegarde auto n’a été faite aujourd’hui :
  ///   - Crée / utilise un dossier interne : `<documentsDir>/manager_backups/`
  ///   - Fichier de type `manager_autobackup_YYYY-MM-DD.json`
  ///
  /// Retourne :
  ///   - `null` si aucune sauvegarde n’a été faite (déjà faite aujourd’hui)
  ///   - le chemin complet du fichier JSON créé sinon.
  Future<String?> autoDailyBackupIfNeeded() async {
    final prefs = await SharedPreferences.getInstance();

    final today = DateTime.now().toIso8601String().substring(0, 10);
    final last = prefs.getString(_kLastAutoBackupDateKey);

    if (last == today) {
      // Déjà sauvegardé aujourd’hui
      return null;
    }

    final dir = await getApplicationDocumentsDirectory();
    final backupDir = Directory(p.join(dir.path, 'manager_backups'));

    if (!await backupDir.exists()) {
      await backupDir.create(recursive: true);
    }

    final fileName = 'manager_autobackup_$today.json';
    final filePath = p.join(backupDir.path, fileName);

    final payload = await _buildBackupPayload(
      note: 'Sauvegarde automatique du $today',
    );
    final encoded = const JsonEncoder.withIndent('  ').convert(payload);

    await File(filePath).writeAsString(encoded, encoding: const Utf8Codec());

    await prefs.setString(_kLastAutoBackupDateKey, today);
    await prefs.setString(_kLastAutoBackupPathKey, filePath);

    return filePath;
  }

  /// Permet de lire le dernier chemin de sauvegarde (auto ou manuelle).
  static Future<String?> getLastBackupPath() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kLastAutoBackupPathKey);
  }

  // ---------------------------------------------------------------------------
  // PUBLIC : RESTAURATION
  // ---------------------------------------------------------------------------

  /// Restauration à partir d’un fichier JSON (chemin absolu).
  ///
  /// ⚠ Attention : cette méthode :
  /// - n’efface pas les données existantes
  /// - remplace / crée les documents mentionnés dans le JSON
  ///
  /// Elle restaure :
  /// - `pages` 1..10 (rubriques + items)
  /// - `collections` (agenda, priorities, tasks, archives, trash, etc.)
  Future<void> importManualBackupFromFile(String filePath) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw Exception('Fichier introuvable: $filePath');
    }

    final content = await file.readAsString();
    final dynamic decoded = jsonDecode(content);

    if (decoded is! Map<String, dynamic>) {
      throw Exception('Format JSON invalide (racine non-objet).');
    }

    final map = Map<String, dynamic>.from(decoded);

    // Optionnel : on peut vérifier le champ "app"
    if (map['app'] != null && map['app'] != appName) {
      debugPrint(
        '⚠ Attention : le champ "app" dans le backup est "${map['app']}", '
        'alors que cette app est "$appName".',
      );
    }

    final pages = map['pages'];
    if (pages is Map) {
      await _restorePages(Map<String, dynamic>.from(pages));
    }

    final collections = map['collections'];
    if (collections is Map) {
      await _restoreCollections(Map<String, dynamic>.from(collections));
    }

    // Les labels sont stockés dans Firestore via FirestoreService, on peut
    // éventuellement les restaurer ici plus tard si besoin.
  }

  // ---------------------------------------------------------------------------
  // CONSTRUCTION DU JSON DE SAUVEGARDE
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>> _buildBackupPayload({String? note}) async {
    final now = DateTime.now().toIso8601String();

    final labels = await _loadLabels();
    final pages = await _loadPages1to10();
    final collections = await _loadCollections();

    return <String, dynamic>{
      'app': appName,
      'version': backupVersion,
      'exportedAt': now,
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      'labels': labels,
      'pages': pages,
      'collections': collections,
    };
  }

  // -- LABELS ------------------------------------------------------------------

  /// Récupère les labels des pages 1..10 via FirestoreService.
  Future<Map<String, dynamic>> _loadLabels() async {
    final result = <String, dynamic>{};

    try {
      final pages = await FirestoreService().fixedPages1to10WithLabels();
      for (final p in pages) {
        final id = (p['id'] ?? '').toString();
        if (id.isEmpty) continue;
        final lbl = (p['label'] ?? '').toString();
        result[id] = {'label': lbl};
      }
    } catch (e, st) {
      debugPrint('Erreur lors du chargement des labels: $e\n$st');
    }

    return result;
  }

  // -- PAGES 1..10 ------------------------------------------------------------

  /// Sauvegarde la structure des pages 1..10 :
  /// pages[pageId].rubriques[rubriqueId].data + .items[itemId].data
  Future<Map<String, dynamic>> _loadPages1to10() async {
    final pages = <String, dynamic>{};

    for (final pageId in List.generate(10, (i) => '${i + 1}')) {
      final rubriquesMap = <String, dynamic>{};

      try {
        final rubriquesSnap = await _db.collection(pageId).get();
        for (final rubriqueDoc in rubriquesSnap.docs) {
          final rubriqueData =
              _encodeMap(Map<String, dynamic>.from(rubriqueDoc.data()));

          final itemsMap = <String, dynamic>{};
          try {
            final itemsSnap =
                await rubriqueDoc.reference.collection('items').get();
            for (final itemDoc in itemsSnap.docs) {
              final itemData =
                  _encodeMap(Map<String, dynamic>.from(itemDoc.data()));
              itemsMap[itemDoc.id] = {
                'data': itemData,
              };
            }
          } catch (e, st) {
            debugPrint(
                'Erreur lors du chargement des items de $pageId/${rubriqueDoc.id}: $e\n$st');
          }

          rubriquesMap[rubriqueDoc.id] = {
            'data': rubriqueData,
            'items': itemsMap,
          };
        }
      } catch (e, st) {
        debugPrint('Erreur lors du chargement de la page $pageId: $e\n$st');
      }

      pages[pageId] = {
        'rubriques': rubriquesMap,
      };
    }

    return pages;
  }

  // -- COLLECTIONS GÉNÉRIQUES -------------------------------------------------

  /// Sauvegarde les collections Firestore définies dans [allCollections].
  ///
  /// Format :
  ///   "collections": {
  ///     "agenda": { "docs": { "<id>": { ... } } },
  ///     ...
  ///   }
  Future<Map<String, dynamic>> _loadCollections() async {
    final result = <String, dynamic>{};

    for (final colName in allCollections()) {
      final docsMap = <String, dynamic>{};

      try {
        final snap = await _db.collection(colName).get();
        for (final doc in snap.docs) {
          final data = _encodeMap(Map<String, dynamic>.from(doc.data()));
          docsMap[doc.id] = data;
        }
      } catch (e, st) {
        // Certaines collections n'existent peut-être pas, on ignore l’erreur.
        debugPrint(
            'Erreur lors du chargement de la collection $colName: $e\n$st');
      }

      result[colName] = {
        'docs': docsMap,
      };
    }

    return result;
  }

  // ---------------------------------------------------------------------------
  // RESTAURATION : PAGES
  // ---------------------------------------------------------------------------

  Future<void> _restorePages(Map<String, dynamic> pages) async {
    for (final entry in pages.entries) {
      final pageId = entry.key;
      final pageVal = entry.value;
      if (pageVal is! Map) continue;

      final rubriques = pageVal['rubriques'];
      if (rubriques is! Map) continue;

      final rubriquesMap = Map<String, dynamic>.from(rubriques);

      for (final rubEntry in rubriquesMap.entries) {
        final rubriqueId = rubEntry.key;
        final rubriqueVal = rubEntry.value;
        if (rubriqueVal is! Map) continue;

        final rubriqueData = rubriqueVal['data'];
        final items = rubriqueVal['items'];

        if (rubriqueData is! Map) continue;

        final rubriqueRef = _db.collection(pageId).doc(rubriqueId);

        try {
          await rubriqueRef.set(Map<String, dynamic>.from(rubriqueData));
        } catch (e, st) {
          debugPrint(
              'Erreur lors de la restauration de la rubrique $pageId/$rubriqueId: $e\n$st');
          continue;
        }

        if (items is Map) {
          final itemsMap = Map<String, dynamic>.from(items);
          for (final itemEntry in itemsMap.entries) {
            final itemId = itemEntry.key;
            final itemVal = itemEntry.value;
            if (itemVal is! Map) continue;

            final itemData = itemVal['data'];
            if (itemData is! Map) continue;

            try {
              await rubriqueRef
                  .collection('items')
                  .doc(itemId)
                  .set(Map<String, dynamic>.from(itemData));
            } catch (e, st) {
              debugPrint(
                  'Erreur lors de la restauration de $pageId/$rubriqueId/items/$itemId: $e\n$st');
            }
          }
        }
      }
    }
  }

  // ---------------------------------------------------------------------------
  // RESTAURATION : COLLECTIONS
  // ---------------------------------------------------------------------------

  Future<void> _restoreCollections(Map<String, dynamic> collections) async {
    for (final colEntry in collections.entries) {
      final colName = colEntry.key;
      final colVal = colEntry.value;
      if (colVal is! Map) continue;

      final docs = colVal['docs'];
      if (docs is! Map) continue;

      final docsMap = Map<String, dynamic>.from(docs);

      for (final docEntry in docsMap.entries) {
        final docId = docEntry.key;
        final docData = docEntry.value;
        if (docData is! Map) continue;

        try {
          await _db
              .collection(colName)
              .doc(docId)
              .set(Map<String, dynamic>.from(docData));
        } catch (e, st) {
          debugPrint(
              'Erreur lors de la restauration de $colName/$docId: $e\n$st');
        }
      }
    }
  }

  // ---------------------------------------------------------------------------
  // ENCODAGE JSON SÛR (Timestamp → String, etc.)
  // ---------------------------------------------------------------------------

  /// Encode proprement toutes les valeurs d’une map pour être JSON-safe.
  Map<String, dynamic> _encodeMap(Map<String, dynamic> data) {
    final out = <String, dynamic>{};
    data.forEach((key, value) {
      out[key] = _encodeValue(value);
    });
    return out;
  }

  dynamic _encodeValue(dynamic value) {
    if (value == null) return null;

    if (value is num || value is String || value is bool) return value;

    if (value is DateTime) return value.toIso8601String();

    if (value is Timestamp) {
      // ✅ Évite l’erreur "Instance of 'Timestamp'" au jsonEncode
      return value.toDate().toIso8601String();
    }

    if (value is GeoPoint) {
      return {
        '__type': 'geopoint',
        'lat': value.latitude,
        'lng': value.longitude,
      };
    }

    if (value is DocumentReference) {
      return {
        '__type': 'ref',
        'path': value.path,
      };
    }

    if (value is Iterable) {
      return value.map(_encodeValue).toList();
    }

    if (value is Map) {
      final m = <String, dynamic>{};
      value.forEach((k, v) {
        m[k.toString()] = _encodeValue(v);
      });
      return m;
    }

    // Fallback : on convertit en string
    return value.toString();
  }
}
