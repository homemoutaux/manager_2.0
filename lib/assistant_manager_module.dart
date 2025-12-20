// lib/assistant_manager_module.dart
// Stockage local :
// - Android/iOS/Windows/Linux -> SQLite (sqflite)
// - Web -> stockage mémoire (pas de sqflite, plus d’erreur “databaseFactory not initialized”)

import 'dart:convert';
import 'dart:io' show File, Directory; // OK: non utilisé sur web
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:csv/csv.dart';
import 'package:file_picker/file_picker.dart';
import 'services/glossary_resolver.dart';

/// ==========================
/// Normalisation FR (accents)
/// ==========================
String _removeDiacritics(String s) {
  const map = {
    'à':'a','á':'a','â':'a','ä':'a','ã':'a','å':'a','ā':'a',
    'ç':'c','ć':'c','č':'c',
    'è':'e','é':'e','ê':'e','ë':'e','ē':'e','ė':'e','ę':'e',
    'î':'i','ï':'i','í':'i','ī':'i','į':'i','ì':'i',
    'ñ':'n','ń':'n',
    'ô':'o','ö':'o','ò':'o','ó':'o','õ':'o','ø':'o','ō':'o',
    'û':'u','ü':'u','ù':'u','ú':'u','ū':'u',
    'ÿ':'y','ý':'y',
    'Æ':'ae','æ':'ae','œ':'oe','Œ':'oe'
  };
  final sb = StringBuffer();
  for (final ch in s.split('')) {
    sb.write(map[ch] ?? ch);
  }
  return sb.toString();
}

String _norm(String s) {
  final lower = s.toLowerCase();
  final deacc = _removeDiacritics(lower);
  return deacc
      .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

List<String> _tokens(String text, {int minLen = 3}) {
  final n = _norm(text);
  if (n.isEmpty) return const [];
  return n.split(' ').where((t) => t.length >= minLen).toList(growable: false);
}

String _buildSearchBlob({
  String categorie = '',
  String sousCategorie = '',
  String scenario = '',
  String descriptionBreve = '',
  String tags = '',
  String juridiction = '',
  String refsLegalesWeb = '',
  String refsBonnesPratiquesWeb = '',
  String postureConseillee = '',
  String etapesCles = '',
  String risques = '',
  String escaladeVers = '',
  String piecesAConserver = '',
  String metriquesSuivi = '',
  String priorite = '',
}) {
  final raw = [
    categorie,
    sousCategorie,
    scenario,
    descriptionBreve,
    tags,
    juridiction,
    refsLegalesWeb,
    refsBonnesPratiquesWeb,
    postureConseillee,
    etapesCles,
    risques,
    escaladeVers,
    piecesAConserver,
    metriquesSuivi,
    priorite,
  ].where((s) => s.trim().isNotEmpty).join(' ');
  return _norm(raw);
}

/// ==========================
/// DB / MEM (selon plateforme)
/// ==========================
class AssistantDB {
  AssistantDB._();
  static final AssistantDB instance = AssistantDB._();

  Database? _db;

  // ---- Mode web (mémoire) ----
  final List<Map<String, Object?>> _mem = [];

  static Future<void> ensureInitialized() async {
    if (kIsWeb) return;
    // Ouverture paresseuse dans _openDatabase()
  }

  Future<Database> _openDatabase() async {
    if (_db != null) return _db!;
    final dbDir = await getDatabasesPath();
    final path = p.join(dbDir, 'assistant_manager.db');

    _db = await openDatabase(
      path,
      version: 3,
      onCreate: (db, version) async => _createSchema(db),
      onUpgrade: (db, oldV, newV) async {
        if (oldV < 2) {
          await db.execute('DROP TABLE IF EXISTS scenarios');
          await _createSchema(db);
        }
        if (oldV < 3) {
          await db.execute('ALTER TABLE scenarios ADD COLUMN searchBlob TEXT');
          await db.execute('CREATE INDEX IF NOT EXISTS idx_scenarios_searchblob ON scenarios(searchBlob)');
        }
      },
    );
    return _db!;
  }

  static Future<void> _createSchema(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS scenarios (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        categorie TEXT,
        sousCategorie TEXT,
        scenario TEXT,
        descriptionBreve TEXT,
        tags TEXT,
        juridiction TEXT,
        refsLegalesWeb TEXT,
        refsBonnesPratiquesWeb TEXT,
        postureConseillee TEXT,
        etapesCles TEXT,
        risques TEXT,
        escaladeVers TEXT,
        piecesAConserver TEXT,
        metriquesSuivi TEXT,
        priorite TEXT,
        searchBlob TEXT
      )
    ''');

    await db.execute('CREATE INDEX IF NOT EXISTS idx_scenarios_text ON scenarios(scenario, descriptionBreve, tags, categorie, sousCategorie, juridiction)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_scenarios_searchblob ON scenarios(searchBlob)');
  }

  // ---- API mémoire (web) ----
  int memCount() => _mem.length;
  void memClear() => _mem.clear();
  void memInsertAll(List<Map<String, Object?>> rows) {
    _mem
      ..clear()
      ..addAll(rows);
  }

  List<Map<String, Object?>> memSearchAnd(List<String> toks) =>
      _mem.where((m) {
        final sb = (m['searchBlob'] ?? '').toString();
        return toks.every((t) => sb.contains(t));
      }).toList();

  List<Map<String, Object?>> memSearchOr(List<String> toks) =>
      _mem.where((m) {
        final sb = (m['searchBlob'] ?? '').toString();
        return toks.any((t) => sb.contains(t));
      }).toList();

  List<Map<String, Object?>> memSearchLike(String q) =>
      _mem.where((m) => (m['searchBlob'] ?? '').toString().contains(q)).toList();

  List<Map<String, Object?>> memRecent({int limit = 50}) {
    final copy = List<Map<String, Object?>>.from(_mem);
    copy.sort((a, b) => ((b['id'] ?? 0) as int).compareTo((a['id'] ?? 0) as int));
    return copy.take(limit).toList();
  }
}

/// ==========================
/// ENTITÉ + REPO
/// ==========================
class Scenario {
  final int? id;
  final String categorie;
  final String sousCategorie;
  final String scenario;
  final String descriptionBreve;
  final String tags;
  final String juridiction;
  final String refsLegalesWeb;
  final String refsBonnesPratiquesWeb;
  final String postureConseillee;
  final String etapesCles;
  final String risques;
  final String escaladeVers;
  final String piecesAConserver;
  final String metriquesSuivi;
  final String priorite;

  Scenario({
    this.id,
    required this.categorie,
    required this.sousCategorie,
    required this.scenario,
    required this.descriptionBreve,
    required this.tags,
    required this.juridiction,
    required this.refsLegalesWeb,
    required this.refsBonnesPratiquesWeb,
    required this.postureConseillee,
    required this.etapesCles,
    required this.risques,
    required this.escaladeVers,
    required this.piecesAConserver,
    required this.metriquesSuivi,
    required this.priorite,
  });

  factory Scenario.fromMap(Map<String, Object?> m) => Scenario(
        id: m['id'] as int?,
        categorie: (m['categorie'] ?? '').toString(),
        sousCategorie: (m['sousCategorie'] ?? '').toString(),
        scenario: (m['scenario'] ?? '').toString(),
        descriptionBreve: (m['descriptionBreve'] ?? '').toString(),
        tags: (m['tags'] ?? '').toString(),
        juridiction: (m['juridiction'] ?? '').toString(),
        refsLegalesWeb: (m['refsLegalesWeb'] ?? '').toString(),
        refsBonnesPratiquesWeb: (m['refsBonnesPratiquesWeb'] ?? '').toString(),
        postureConseillee: (m['postureConseillee'] ?? '').toString(),
        etapesCles: (m['etapesCles'] ?? '').toString(),
        risques: (m['risques'] ?? '').toString(),
        escaladeVers: (m['escaladeVers'] ?? '').toString(),
        piecesAConserver: (m['piecesAConserver'] ?? '').toString(),
        metriquesSuivi: (m['metriquesSuivi'] ?? '').toString(),
        priorite: (m['priorite'] ?? '').toString(),
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'categorie': categorie,
        'sousCategorie': sousCategorie,
        'scenario': scenario,
        'descriptionBreve': descriptionBreve,
        'tags': tags,
        'juridiction': juridiction,
        'refsLegalesWeb': refsLegalesWeb,
        'refsBonnesPratiquesWeb': refsBonnesPratiquesWeb,
        'postureConseillee': postureConseillee,
        'etapesCles': etapesCles,
        'risques': risques,
        'escaladeVers': escaladeVers,
        'piecesAConserver': piecesAConserver,
        'metriquesSuivi': metriquesSuivi,
        'priorite': priorite,
      };
}

class ScenarioRepository {
  final AssistantDB _db;
  ScenarioRepository(this._db);

  Future<int> count() async {
    if (kIsWeb) return _db.memCount();
    final db = await _db._openDatabase();
    final x = await db.rawQuery('SELECT COUNT(*) AS c FROM scenarios');
    return Sqflite.firstIntValue(x) ?? 0;
  }

  Future<void> insertAll(List<Scenario> items) async {
    if (kIsWeb) {
      var autoId = 0;
      final rows = <Map<String, Object?>>[];
      for (final s in items) {
        final searchBlob = _buildSearchBlob(
          categorie: s.categorie,
          sousCategorie: s.sousCategorie,
          scenario: s.scenario,
          descriptionBreve: s.descriptionBreve,
          tags: s.tags,
          juridiction: s.juridiction,
          refsLegalesWeb: s.refsLegalesWeb,
          refsBonnesPratiquesWeb: s.refsBonnesPratiquesWeb,
          postureConseillee: s.postureConseillee,
          etapesCles: s.etapesCles,
          risques: s.risques,
          escaladeVers: s.escaladeVers,
          piecesAConserver: s.piecesAConserver,
          metriquesSuivi: s.metriquesSuivi,
          priorite: s.priorite,
        );
        final row = s.toMap()
          ..['id'] = ++autoId
          ..['searchBlob'] = searchBlob;
        rows.add(row);
      }
      _db.memInsertAll(rows);
      return;
    }

    final db = await _db._openDatabase();
    await db.transaction((txn) async {
      await txn.delete('scenarios');
      for (final s in items) {
        final searchBlob = _buildSearchBlob(
          categorie: s.categorie,
          sousCategorie: s.sousCategorie,
          scenario: s.scenario,
          descriptionBreve: s.descriptionBreve,
          tags: s.tags,
          juridiction: s.juridiction,
          refsLegalesWeb: s.refsLegalesWeb,
          refsBonnesPratiquesWeb: s.refsBonnesPratiquesWeb,
          postureConseillee: s.postureConseillee,
          etapesCles: s.etapesCles,
          risques: s.risques,
          escaladeVers: s.escaladeVers,
          piecesAConserver: s.piecesAConserver,
          metriquesSuivi: s.metriquesSuivi,
          priorite: s.priorite,
        );
        final row = s.toMap()..['searchBlob'] = searchBlob;
        await txn.insert('scenarios', row);
      }
    });
  }

  Future<List<Scenario>> search(String query) async {
    final normQ = _norm(query);
    final toks = _tokens(normQ);

    if (kIsWeb) {
      if (toks.isNotEmpty) {
        final rows = _db.memSearchAnd(toks);
        if (rows.isNotEmpty) {
          debugPrint('[Assistant] web AND -> ${rows.length}');
          return rows.map(Scenario.fromMap).toList();
        }
      }
      if (toks.length >= 2) {
        final rows = _db.memSearchOr(toks);
        if (rows.isNotEmpty) {
          debugPrint('[Assistant] web OR -> ${rows.length}');
          return rows.map(Scenario.fromMap).toList();
        }
      }
      if (normQ.isNotEmpty) {
        final rows = _db.memSearchLike(normQ);
        if (rows.isNotEmpty) {
          debugPrint('[Assistant] web LIKE -> ${rows.length}');
          return rows.map(Scenario.fromMap).toList();
        }
      }
      final recent = _db.memRecent(limit: 50);
      debugPrint('[Assistant] web recent -> ${recent.length}');
      return recent.map(Scenario.fromMap).toList();
    }

    final db = await _db._openDatabase();

    if (toks.isNotEmpty) {
      final where = List.generate(toks.length, (_) => 'searchBlob LIKE ?').join(' AND ');
      final args = toks.map((t) => '%$t%').toList();
      final rows = await db.query('scenarios', where: where, whereArgs: args, orderBy: 'id DESC');
      if (rows.isNotEmpty) {
        debugPrint('[Assistant] AND -> ${rows.length}');
        return rows.map((e) => Scenario.fromMap(e)).toList();
      }
    }

    if (toks.length >= 2) {
      final where = List.generate(toks.length, (_) => 'searchBlob LIKE ?').join(' OR ');
      final args = toks.map((t) => '%$t%').toList();
      final rows = await db.query('scenarios', where: where, whereArgs: args, orderBy: 'id DESC');
      if (rows.isNotEmpty) {
        debugPrint('[Assistant] OR -> ${rows.length}');
        return rows.map((e) => Scenario.fromMap(e)).toList();
      }
    }

    if (normQ.isNotEmpty) {
      final rows = await db.query('scenarios', where: 'searchBlob LIKE ?', whereArgs: ['%$normQ%'], orderBy: 'id DESC');
      if (rows.isNotEmpty) {
        debugPrint('[Assistant] LIKE -> ${rows.length}');
        return rows.map((e) => Scenario.fromMap(e)).toList();
      }
    }

    final recent = await db.query('scenarios', orderBy: 'id DESC', limit: 50);
    debugPrint('[Assistant] recent -> ${recent.length}');
    return recent.map((e) => Scenario.fromMap(e)).toList();
  }
}

/// ==========================
/// IMPORT CSV (picker)
/// ==========================
class CsvImporter {
  static Future<int> importFromPicker(BuildContext context) async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv'],
      withData: true, // important pour web
    );
    if (res == null) return 0;

    // ---- Web : on lit directement les bytes du picker ----
    if (kIsWeb) {
      final bytes = res.files.single.bytes;
      if (bytes == null) {
        _toast(context, 'Sélection invalide.');
        return 0;
      }
      final content = utf8.decode(bytes);
      final count = await importFromCsvString(content);
      _toast(context, 'Import terminé : $count scénario(s)');
      return count;
    }

    // ---- Mobile/Desktop : on passe par un File ----
    File? file;
    if (res.files.single.bytes != null) {
      final tmpDir = await getTemporaryDirectoryPath();
      final path = p.join(tmpDir, 'assistant_import.csv');
      final f = File(path);
      await f.writeAsBytes(res.files.single.bytes!);
      file = f;
    } else if (res.files.single.path != null) {
      file = File(res.files.single.path!);
    }
    if (file == null) {
      _toast(context, 'Sélection invalide.');
      return 0;
    }

    final count = await importFromCsvFile(file);
    _toast(context, 'Import terminé : $count scénario(s)');
    return count;
  }

  static Future<int> importFromCsvFile(File file) async {
    final raw = await file.readAsString();
    return importFromCsvString(raw);
  }

  static Future<int> importFromCsvString(String raw) async {
    final content = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

    final firstLine = content.contains('\n') ? content.substring(0, content.indexOf('\n')) : content;
    final useSemicolon = firstLine.split(';').length > firstLine.split(',').length;
    final delimiter = useSemicolon ? ';' : ',';

    final rows = const CsvToListConverter(shouldParseNumbers: false).convert(
      content,
      fieldDelimiter: delimiter,
      eol: '\n',
    );
    if (rows.isEmpty) return 0;

    final header = rows.first.map((e) => e.toString().trim()).toList();
    int idx(List<String> keys) {
      for (final k in keys) {
        final i = header.indexWhere((h) => h.toLowerCase() == k.toLowerCase());
        if (i >= 0) return i;
      }
      return -1;
    }

    final iCategorie = idx(['categorie']);
    final iSousCategorie = idx(['sous_categorie', 'sousCategorie']);
    final iScenario = idx(['scenario']);
    final iDesc = idx(['description_breve', 'descriptionBreve']);
    final iTags = idx(['tags']);
    final iJurid = idx(['juridiction']);
    final iLegals = idx(['refs_legales_web', 'refsLegalesWeb', 'refs_legales']);
    final iBest = idx(['refs_bonnes_pratiques_web', 'refsBonnesPratiquesWeb', 'refs_bonnes_pratiques']);
    final iPosture = idx(['posture_conseillee', 'postureConseillee']);
    final iEtapes = idx(['etapes_cles', 'etapesCles']);
    final iRisques = idx(['risques']);
    final iEscalade = idx(['escalade_vers', 'escaladeVers']);
    final iPieces = idx(['pieces_a_conserver', 'piecesAConserver']);
    final iMetriques = idx(['metriques_suivi', 'metriquesSuivi']);
    final iPriorite = idx(['priorite']);

    final items = <Scenario>[];
    for (var r = 1; r < rows.length; r++) {
      final row = rows[r] as List<dynamic>;
      String getVal(int i) => (i >= 0 && i < row.length && row[i] != null) ? row[i].toString() : '';

      items.add(
        Scenario(
          categorie: getVal(iCategorie),
          sousCategorie: getVal(iSousCategorie),
          scenario: getVal(iScenario),
          descriptionBreve: getVal(iDesc),
          tags: getVal(iTags),
          juridiction: getVal(iJurid),
          refsLegalesWeb: getVal(iLegals),
          refsBonnesPratiquesWeb: getVal(iBest),
          postureConseillee: getVal(iPosture),
          etapesCles: getVal(iEtapes),
          risques: getVal(iRisques),
          escaladeVers: getVal(iEscalade),
          piecesAConserver: getVal(iPieces),
          metriquesSuivi: getVal(iMetriques),
          priorite: getVal(iPriorite),
        ),
      );
    }

    final repo = ScenarioRepository(AssistantDB.instance);
    await repo.insertAll(items);
    debugPrint('[Assistant] CSV import: inserted ${items.length} scenarios');
    return items.length;
  }

  static Future<String> getTemporaryDirectoryPath() async {
    // Utilise le dossier DB (accessible sur mobile/desktop).
    final dbDir = await getDatabasesPath();
    final tmpDir = p.join(dbDir, 'tmp');
    await Directory(tmpDir).create(recursive: true);
    return tmpDir;
  }

  static void _toast(BuildContext context, String msg) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}

/// ==========================
/// MOTEUR + RÉSULTATS
/// ==========================
class AssistantEngine {
  final ScenarioRepository _repo;
  AssistantEngine(this._repo);

  Future<List<AssistantSearchResult>> search(String userQuery) async {
    return (await _repo.search(userQuery)).map((s) => AssistantSearchResult(s, 1.0)).toList();
  }
}

class AssistantSearchResult {
  final Scenario scenario;
  final double score;
  AssistantSearchResult(this.scenario, this.score);
}

/// Format choisi
enum AdviceVersion { short, long }

class ScenarioSelectedResult {
  final Scenario scenario;
  final String renderedAdvice; // version choisie (compat ascendante)
  final String originalText;

  // Ajouts pour le double format
  final String renderedShort;
  final String renderedLong;
  final AdviceVersion selectedVersion;

  ScenarioSelectedResult({
    required this.scenario,
    required this.renderedAdvice,
    required this.originalText,
    required this.renderedShort,
    required this.renderedLong,
    required this.selectedVersion,
  });

  String suggestedTitle({int max = 60}) {
    final src = originalText.trim().isNotEmpty ? originalText : scenario.scenario;
    if (src.length <= max) return src;
    return src.substring(0, max).trimRight() + '…';
  }
}

/// ==========================
/// Rendus Markdown (court/long)
/// ==========================
String _renderShort(Scenario s) {
  final b = StringBuffer();
  b.writeln('**${s.scenario}**');

  if (s.postureConseillee.isNotEmpty) { b.writeln('\n🧭 **Posture recommandée**'); b.writeln(s.postureConseillee.trim()); }
  if (s.risques.isNotEmpty)           { b.writeln('\n⚠️ **Risques**');           b.writeln(s.risques.trim()); }
  if (s.escaladeVers.isNotEmpty)      { b.writeln('\n📣 **Escalade**');          b.writeln(s.escaladeVers.trim()); }

  return b.toString().trim();
}

/// Version longue = courte + “Marche à suivre détaillée”
String _renderLong(Scenario s) {
  final short = _renderShort(s);

  // Si etapesCles sont déjà renseignées dans le CSV, on s’en sert.
  // Sinon, on propose une trame générique pragmatique.
  final marche = (s.etapesCles).trim().isEmpty
      ? '''
**Marche à suivre détaillée**

1. **Cadrage immédiat & sécurisation**
   - Stopper la situation ; isoler les personnes ; rappeler les règles.
2. **Collecte de faits (FIShbone)**
   - Faits datés, verbatim, témoins, éléments matériels.
3. **Entretien de recadrage**
   - Exposer faits/impacts, attentes, plan d’actions & échéances.
4. **Traçabilité & alerte RH**
   - Compte-rendu concis, pièces à conserver, alerte si dérive.
5. **Escalade / Santé & Sécurité si besoin**
   - Référent harcèlement, CSE, HSE ; consignes écrites.
6. **Suivi / Mesure**
   - Vérifier application ; mesurer climat ; clôturer ou réajuster.
'''.trim()
      : '**Marche à suivre détaillée**\n\n${s.etapesCles.trim()}';

  return [
    short,
    '',
    marche,
  ].where((x) => x.trim().isNotEmpty).join('\n');
}

/// ==========================
/// UI — BottomSheet
/// ==========================
class SituationAssistantSheet extends StatefulWidget {
  const SituationAssistantSheet({
    super.key,
    this.onValidated,
    this.onSave,
    this.onMove,
    this.onTrash,
  });

  final void Function(ScenarioSelectedResult result)? onValidated;
  final Future<void> Function(ScenarioSelectedResult result)? onSave;
  final Future<void> Function(ScenarioSelectedResult result)? onMove;
  final Future<void> Function(ScenarioSelectedResult result)? onTrash;

  @override
  State<SituationAssistantSheet> createState() => _SituationAssistantSheetState();
}

class _SituationAssistantSheetState extends State<SituationAssistantSheet> {
  final _controller = TextEditingController();
  bool _loading = false;
  List<AssistantSearchResult> _results = [];
  String _statusMessage = '';

  // ⬇️ Ajout : choix du format
  AdviceVersion _version = AdviceVersion.short;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _runSearch() async {
    try {
      final text = _controller.text.trim();
      if (text.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Saisissez ou dictez la situation avant de rechercher.')),
        );
        return;
      }

      debugPrint('[Assistant] Search start, raw="$text"');

      setState(() {
        _loading = true;
        _results = [];
        _statusMessage = '';
      });

      final repo = ScenarioRepository(AssistantDB.instance);
      final n = await repo.count();
      if (n == 0) {
        setState(() {
          _loading = false;
          _statusMessage = 'Aucune donnée importée. Rendez-vous dans Paramètres > Import CSV.';
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Aucune donnée. Importez le CSV dans Paramètres.')),
          );
        }
        return;
      }

      final engine = AssistantEngine(repo);
      final res = await engine.search(text);

      setState(() {
        _results = res;
        _loading = false;
        _statusMessage = res.isEmpty
            ? 'Aucun résultat net. Ajoutez des mots-clés (ex. "insulte", "conflit", "entretien").'
            : '';
      });

      debugPrint('[Assistant] Search end, results=${res.length}');
    } catch (e, st) {
      debugPrint('[Assistant] Search error: $e\n$st');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _statusMessage = 'Erreur lors de la recherche.';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur: $e')),
      );
    }
  }

  Future<void> _showActionSheet(ScenarioSelectedResult result) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: false,
      builder: (_) {
        final title = result.suggestedTitle();
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: Text(title),
                  subtitle: Text(
                    result.renderedAdvice,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Divider(),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: widget.onSave == null
                            ? null
                            : () async {
                                Navigator.of(context).pop();
                                await widget.onSave!(result);
                                if (mounted) Navigator.of(context).maybePop();
                              },
                        icon: const Icon(Icons.save_outlined),
                        label: const Text('Enregistrer'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: widget.onMove == null
                            ? null
                            : () async {
                                Navigator.of(context).pop();
                                await widget.onMove!(result);
                                if (mounted) Navigator.of(context).maybePop();
                              },
                        icon: const Icon(Icons.drive_file_move_outlined),
                        label: const Text('Déplacer'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: widget.onTrash == null
                        ? null
                        : () async {
                            Navigator.of(context).pop();
                            await widget.onTrash!(result);
                            if (mounted) Navigator.of(context).maybePop();
                          },
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Corbeille'),
                  ),
                ),
                const SizedBox(height: 4),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Annuler'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _confirm(AssistantSearchResult r) async {
    final s = r.scenario;

    // ⬇️ on calcule les deux versions + on choisit celle demandée
    final shortMd = _renderShort(s);
    final longMd  = _renderLong(s);
    final chosen  = _version == AdviceVersion.long ? longMd : shortMd;

    // Aperçu : on affiche la version choisie
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Row(
          children: [
            const Expanded(
              child: Text('Cette réponse correspond-elle à votre besoin ?'),
            ),
            IconButton(
              tooltip: 'Voir les définitions liées à cette réponse',
              icon: const Icon(Icons.settings_outlined),
              onPressed: () async {
                final entries = await GlossaryResolver.instance.entriesForText(chosen);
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
          ],
        ),
        content: SingleChildScrollView(child: Text(chosen)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Non'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.check),
            label: const Text('Oui'),
          ),
        ],
      ),
    );

    if (ok != true) return;

    final original = _controller.text.trim();
    final result = ScenarioSelectedResult(
      scenario: s,
      renderedAdvice: chosen,
      originalText: original,
      renderedShort: shortMd,
      renderedLong: longMd,
      selectedVersion: _version,
    );

    final hasActions = widget.onSave != null || widget.onMove != null || widget.onTrash != null;
    if (!hasActions && widget.onValidated != null) {
      widget.onValidated!(result);
      if (mounted) Navigator.of(context).pop();
      return;
    }

    await _showActionSheet(result);
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(height: 4, width: 48, decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(4))),
            const SizedBox(height: 8),

            // Saisie
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12.0),
              child: TextField(
                controller: _controller,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _runSearch(),
                decoration: InputDecoration(
                  labelText: 'Dictez/Écrivez votre situation',
                  hintText: 'Ex: “Deux salariés s’insultent, que faire ?”',
                  prefixIcon: const Icon(Icons.mic_none),
                  suffixIcon: IconButton(icon: const Icon(Icons.send), onPressed: _runSearch),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),

            // ⬇️ Sélecteur Courte/Longue
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text('Format de fiche :', style: TextStyle(fontWeight: FontWeight.w600)),
                    ChoiceChip(
                      label: const Text('Courte'),
                      selected: _version == AdviceVersion.short,
                      onSelected: (_) => setState(() => _version = AdviceVersion.short),
                    ),
                    ChoiceChip(
                      label: const Text('Longue'),
                      selected: _version == AdviceVersion.long,
                      onSelected: (_) => setState(() => _version = AdviceVersion.long),
                    ),
                  ],
                ),
              ),
            ),

            if (_loading) const LinearProgressIndicator(),

            if (!_loading && _statusMessage.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Text(_statusMessage, style: const TextStyle(fontSize: 14)),
              ),

            if (_results.isNotEmpty)
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _results.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final r = _results[i];
                    final s = r.scenario;
                    return ListTile(
                      leading: const Icon(Icons.description_outlined),
                      title: Text(s.scenario.isEmpty ? 'Scénario' : s.scenario),
                      subtitle: Text(
                        '${s.categorie}${s.sousCategorie.isNotEmpty ? ' • ${s.sousCategorie}' : ''}\n${s.descriptionBreve}',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                      isThreeLine: true,
                      onTap: () => _confirm(r),
                    );
                  },
                ),
              ),

            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      icon: const Icon(Icons.search),
                      label: const Text('Rechercher'),
                      onPressed: _runSearch,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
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