import 'note_edit_screen.dart';
import 'planning_screen.dart';
import 'conges_screen.dart';
import 'demande_conges_screen.dart'; // ✅ import ajoutée
import 'grid_notepad_screen.dart';
import 'polycompetence_screen.dart' as rh;
import 'pdca_screen.dart';
import 'table_sheet_screen.dart';
import 'hse/near_miss_form_screen.dart';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'rubrique_items_list_page.dart';
import '../services/firestore_service.dart';
import '../services/email_service.dart';
import '../services/security_settings_service.dart';
import '../services/biometric_helper.dart';

import '../widgets/na_app_bar.dart';
import '../widgets/protect_dialog.dart';

import '../providers/layout_mode_provider.dart';

/// Mode d’affichage (identique à la home, lu dans les prefs)
enum RubriquesLayoutMode {
  tiles,
  explorer,
}

/// Presse-papiers interne pour COPIER/COLLER de rubriques (dossiers)
class _NaClipboard {
  static String? rubCollection;
  static String? rubId;
  static String? rubTitle;

  static bool get hasRubrique => rubCollection != null && rubId != null;
  static void setRubrique({
    required String collection,
    required String id,
    required String title,
  }) {
    rubCollection = collection;
    rubId = id;
    rubTitle = title;
  }

  static void clearRubrique() {
    rubCollection = null;
    rubId = null;
    rubTitle = null;
  }
}


enum RubriquesViewMode { grid, list }

class RubriquesListPage extends StatefulWidget {
  final String collectionName;
  final String title;
  final Color baseColor;
  final String? highlightDocId;

  const RubriquesListPage({
    super.key,
    required this.collectionName,
    required this.title,
    required this.baseColor,
    this.highlightDocId,
  });

  @override
  State<RubriquesListPage> createState() => _RubriquesListPageState();
}

class _RubriquesListPageState extends State<RubriquesListPage> {
  // --- Détection pages racines 1..10 ---
  bool _isRootCollection() {
    const roots = {'1', '2', '3', '4', '5', '6', '7', '8', '9', '10'};
    return roots.contains(widget.collectionName);
  }

  // 🔹 Mode d’affichage (hérité de la home)
  RubriquesLayoutMode _layoutMode = RubriquesLayoutMode.tiles;

  bool _didInitLayoutMode = false;

  /// Aligne _layoutMode sur le provider global (homeLayoutMode)
  /// et charge automatiquement le bon mode d'affichage (grille/liste)
  /// selon le layout courant.
  void _syncLayoutFromProvider() {
    final isExplorer = Provider.of<LayoutModeProvider>(context).isExplorer;
    final next = isExplorer ? RubriquesLayoutMode.explorer : RubriquesLayoutMode.tiles;
    if (!_didInitLayoutMode || _layoutMode != next) {
      _didInitLayoutMode = true;
      _layoutMode = next;
      // charge la préférence de vue associée à ce mode (et applique des defaults propres)
      _loadViewModeForLayout(isExplorer);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncLayoutFromProvider();
  }

  Future<void> _addRubriqueQuick(String title) async {
    await FirestoreService().addRubrique(widget.collectionName, title);
    if (!mounted) return;
    Navigator.pop(context);
  }

  // --- Création rubrique + item puis ouverture écran adapté ---
  Future<void> _createRubriqueAndOpenItem({
    required String rubriqueTitle,
    required String itemType, // 'pdca' | 'grid' | 'planning' | 'conges' | 'demande_conges' | 'page' | 'polycompetence' | 'table'
    String? itemTitle,
  }) async {
    // 🔹 demander le nom du dossier
    final String? enteredTitle = await _promptForText(
      context,
      'Nom du dossier',
      hint: 'ex: $rubriqueTitle équipe A',
      initialValue: rubriqueTitle,
    );
    if (enteredTitle == null || enteredTitle.trim().isEmpty) {
      return;
    }
    final String finalRubriqueTitle = enteredTitle.trim();

    final db = FirebaseFirestore.instance;

    // 1) créer la rubrique
    final rubriqueRef = await db.collection(widget.collectionName).add({
      'title': finalRubriqueTitle,
      'archived': false,
      'deleted': false,
      'createdAt': FieldValue.serverTimestamp(),
    });

    // 2) créer l’item dedans
    final String finalItemTitle = itemTitle ?? finalRubriqueTitle;
    final itemRef = await db
        .collection('${widget.collectionName}/${rubriqueRef.id}/items')
        .add({
      'title': finalItemTitle,
      'content': '',
      'type': itemType, // ✅ IMPORTANT : type = itemType
      'archived': false,
      'deleted': false,
      'createdAt': FieldValue.serverTimestamp(),
    });

    if (!mounted) return;

    // 3) ouvrir l’écran adapté
    if (itemType == 'pdca') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PdcaScreen(docRef: itemRef, baseColor: widget.baseColor),
        ),
      );
    } else if (itemType == 'table') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => TableSheetScreen(docRef: itemRef, baseColor: widget.baseColor),
        ),
      );
    } else if (itemType == 'grid') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => GridNotepadScreen(docRef: itemRef, baseColor: widget.baseColor),
        ),
      );
    } else if (itemType == 'planning') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PlanningScreen(docRef: itemRef, baseColor: widget.baseColor),
        ),
      );
    } else if (itemType == 'conges') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CongesScreen(docRef: itemRef, baseColor: widget.baseColor),
        ),
      );
    } else if (itemType == 'demande_conges') {
      // ✅ Demande de congés : on ouvre l’écran dédié
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => DemandeCongesScreen(
            docRef: itemRef,
            baseColor: widget.baseColor,
          ),
        ),
      );
    } else if (itemType == 'polycompetence') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => rh.PolyCompetenceScreen(
            docRef: itemRef,
            color: widget.baseColor,
          ),
        ),
      );
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => NoteEditScreen(
            initialTitle: finalItemTitle,
            initialContent: '',
            baseColor: widget.baseColor,
            onSave: (newTitle, newContent) async {
              await FirestoreService().updateItemInRubrique(
                parentCollection: widget.collectionName,
                rubriqueId: rubriqueRef.id,
                itemId: itemRef.id,
                newTitle: newTitle,
                newContent: newContent,
              );
            },
          ),
        ),
      );
    }
  }

  // --- Petit prompt ---
  Future<String?> _promptForText(
    BuildContext context,
    String title, {
    String? hint,
    String? initialValue,
  }) async {
    final ctrl = TextEditingController(text: initialValue ?? '');
    return showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            hintText: hint ?? 'Saisir un libellé',
          ),
          onSubmitted: (_) => Navigator.pop(context, ctrl.text.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, ctrl.text.trim()),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  // ************************************************************
  // *  MENU “+” DES PAGES RACINES
  // ************************************************************
  void _showCreateMenuForRoot() {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        minChildSize: 0.4,
        maxChildSize: 0.95,
        builder: (ctx, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            ListTile(
              leading: const Icon(Icons.create_new_folder_rounded),
              title: const Text('Créer un dossier'),
              onTap: () {
                Navigator.pop(context);
                _addRubrique();
              },
            ),
            ListTile(
              leading: const Icon(Icons.text_snippet_rounded),
              title: const Text('Ajouter du texte libre'),
              onTap: () async {
                Navigator.pop(context);
                await _createRubriqueAndOpenItem(
                  rubriqueTitle: 'Texte libre',
                  itemType: 'page',
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.stacked_bar_chart_rounded),
              title: const Text('PDCA'),
              onTap: () async {
                Navigator.pop(context);
                await _createRubriqueAndOpenItem(
                  rubriqueTitle: 'PDCA',
                  itemType: 'pdca',
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.table_chart_rounded),
              title: const Text('Tableau'),
              onTap: () async {
                Navigator.pop(context);
                await _createRubriqueAndOpenItem(
                  rubriqueTitle: 'Tableau',
                  itemType: 'table',
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.grid_on_rounded),
              title: const Text('Quadrillage'),
              onTap: () async {
                Navigator.pop(context);
                await _createRubriqueAndOpenItem(
                  rubriqueTitle: 'Quadrillage',
                  itemType: 'grid',
                );
              },
            ),

            // RH
            ExpansionTile(
              leading: const Icon(Icons.badge_rounded),
              title: const Text('RH'),
              childrenPadding: const EdgeInsets.only(left: 8),
              children: [
                ListTile(
                  leading: const Icon(Icons.calendar_month),
                  title: const Text('Planning'),
                  onTap: () async {
                    Navigator.pop(context);
                    await _createRubriqueAndOpenItem(
                      rubriqueTitle: 'Planning',
                      itemType: 'planning',
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.grid_3x3_rounded),
                  title: const Text('Grille polycompétence'),
                  onTap: () async {
                    Navigator.pop(context);
                    await _createRubriqueAndOpenItem(
                      rubriqueTitle: 'Grille polycompétence',
                      itemType: 'polycompetence',
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.beach_access_rounded),
                  title: const Text('Congés'),
                  onTap: () async {
                    Navigator.pop(context);
                    await _createRubriqueAndOpenItem(
                      rubriqueTitle: 'Congés',
                      itemType: 'conges',
                    );
                  },
                ),
                // ✅ entrée pour ouvrir directement une Demande de congés
                ListTile(
                  leading: const Icon(Icons.description_rounded),
                  title: const Text('Demande de congés'),
                  onTap: () async {
                    Navigator.pop(context);
                    await _createRubriqueAndOpenItem(
                      rubriqueTitle: 'Demande de congés',
                      itemType: 'demande_conges',
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.warning_amber_rounded),
                  title: const Text('Précurseurs conflits'),
                  onTap: () async {
                    Navigator.pop(context);
                    await _createRubriqueAndOpenItem(
                      rubriqueTitle: 'Précurseurs conflits',
                      itemType: 'page',
                    );
                  },
                ),
              ],
            ),

            // HSE
            ExpansionTile(
              leading: const Icon(Icons.health_and_safety_rounded),
              title: const Text('HSE'),
              childrenPadding: const EdgeInsets.only(left: 8),
              children: [
                ListTile(
                  leading: const Icon(Icons.assignment_turned_in_rounded),
                  title: const Text('Formulaire RPS'),
                  onTap: () async {
                    Navigator.pop(context);
                    await _createRubriqueAndOpenItem(
                      rubriqueTitle: 'Formulaire RPS',
                      itemType: 'page',
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.accessibility_new_rounded),
                  title: const Text('Formulaire TMS'),
                  onTap: () async {
                    Navigator.pop(context);
                    await _createRubriqueAndOpenItem(
                      rubriqueTitle: 'Formulaire TMS',
                      itemType: 'page',
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.school_rounded),
                  title: const Text('Formation sécurité'),
                  onTap: () async {
                    Navigator.pop(context);
                    await _createRubriqueAndOpenItem(
                      rubriqueTitle: 'Formation sécurité',
                      itemType: 'page',
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.report_rounded),
                  title: const Text("Formulaire presqu'accidents"),
                  onTap: () async {
                    Navigator.pop(context);
                    Navigator.of(context).pushNamed(
                      NearMissFormScreen.routeName,
                      arguments: {
                        'collectionName': widget.collectionName,
                        'baseColor': widget.baseColor,
                      },
                    );
                  },
                ),
                ExpansionTile(
                  leading: const Icon(Icons.shield_rounded),
                  title: const Text('Formulaire Audits sécurité'),
                  childrenPadding: const EdgeInsets.only(left: 8),
                  children: List.generate(10, (i) {
                    final n = i + 1;
                    return ListTile(
                      leading: const Icon(Icons.shield_rounded),
                      title: Text('Formulaire sécu poste $n'),
                      onTap: () async {
                        Navigator.pop(context);
                        final label = await _promptForText(
                          context,
                          'Nom du poste $n',
                          hint: 'ex: Emballage / Presse',
                          initialValue: 'Poste $n',
                        );
                        if (label == null || label.isEmpty) return;
                        await _createRubriqueAndOpenItem(
                          rubriqueTitle: 'Formulaire sécu $label',
                          itemType: 'page',
                        );
                      },
                    );
                  }),
                ),
              ],
            ),

            // Audits aux postes
            ExpansionTile(
              leading: const Icon(Icons.assignment_turned_in_rounded),
              title: const Text('Audits aux postes'),
              childrenPadding: const EdgeInsets.only(left: 8),
              children: List.generate(10, (i) {
                final n = i + 1;
                return ListTile(
                  leading: const Icon(Icons.fact_check_rounded),
                  title: Text('Formulaire audit poste $n'),
                  onTap: () async {
                    Navigator.pop(context);
                    final label = await _promptForText(
                      context,
                      'Nom du poste $n',
                      hint: 'ex: Découpe / Finition',
                      initialValue: 'Poste $n',
                    );
                    if (label == null || label.isEmpty) return;
                    await _createRubriqueAndOpenItem(
                      rubriqueTitle: 'Formulaire audit $label',
                      itemType: 'page',
                    );
                  },
                );
              }),
            ),
          ],
        ),
      ),
    );
  }

  
  // --- mode d’affichage local (icônes / liste) ---
  static const String _prefsKeyViewModeTiles = 'rubViewModeTiles';
  static const String _prefsKeyViewModeExplorer = 'rubViewModeExplorer';

  RubriquesViewMode _viewMode = RubriquesViewMode.grid;

  /// Charge le mode d'affichage *spécifique* au layout courant.
  ///
  /// - Tiles/chatoyant  => défaut = grille (icônes côte à côte)
  /// - Explorer         => défaut = liste
  Future<void> _loadViewModeForLayout(bool isExplorer) async {
    final prefs = await SharedPreferences.getInstance();
    final key = isExplorer ? _prefsKeyViewModeExplorer : _prefsKeyViewModeTiles;

    int? index = prefs.getInt(key);

    // Migration douce : si on est en Explorer et que l'ancienne clé existe,
    // on l'utilise en fallback pour ne pas surprendre l'utilisateur.
    if (index == null && isExplorer) {
      index = prefs.getInt('rubViewMode');
    }

    index ??= isExplorer ? RubriquesViewMode.list.index : RubriquesViewMode.grid.index;
    if (index < 0 || index >= RubriquesViewMode.values.length) {
      index = isExplorer ? RubriquesViewMode.list.index : RubriquesViewMode.grid.index;
    }

    if (!mounted) return;
    setState(() {
      _viewMode = RubriquesViewMode.values[index!];
    });
  }

  Future<void> _toggleViewMode() async {
    setState(() {
      _viewMode = _viewMode == RubriquesViewMode.grid
          ? RubriquesViewMode.list
          : RubriquesViewMode.grid;
    });
    final prefs = await SharedPreferences.getInstance();
    final key = _layoutMode == RubriquesLayoutMode.explorer
        ? _prefsKeyViewModeExplorer
        : _prefsKeyViewModeTiles;
    await prefs.setInt(key, _viewMode.index);
  }

// --- état / services ---
  late String _pageTitle;
  Color? _resolvedColor;
  final _service = FirestoreService();

  @override
  void initState() {
    super.initState();
    _pageTitle = widget.title;
    _loadPageColor();
  }

  Future<void> _loadPageColor() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('color_${widget.collectionName}');
    Color? c;
    if (saved != null) {
      try {
        c = Color(int.parse(saved));
      } catch (_) {}
    }
    setState(() => _resolvedColor = c ?? widget.baseColor);
  }

  // --- création simple d’un dossier (rubrique) ---
  void _addRubrique() {
    showDialog(
      context: context,
      builder: (_) {
        final controller = TextEditingController();
        return AlertDialog(
          title: const Text('Nouvelle rubrique'),
          content: TextField(
            controller: controller,
            decoration: const InputDecoration(
              hintText: 'Titre de la rubrique',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler'),
            ),
            ElevatedButton(
              onPressed: () async {
                final title = controller.text.trim();
                if (title.isNotEmpty) {
                  await _service.addRubrique(widget.collectionName, title);
                }
                if (!mounted) return;
                Navigator.pop(context);
              },
              child: const Text('Créer'),
            ),
          ],
        );
      },
    );
  }

  // --- helpers UI ---
  IconData _iconForRubrique(String title) {
    final t = title.toLowerCase();
    if (t.contains('travail')) return Icons.work_rounded;
    if (t.contains('note')) return Icons.note_alt_rounded;
    if (t.contains('mot de passe') ||
        t.contains('mots de passe') ||
        t.contains('password')) {
      return Icons.lock_rounded;
    }
    if (t.contains('course') || t.contains('shopping')) {
      return Icons.shopping_basket_rounded;
    }
    if (t.contains('maison') ||
        t.contains('voyage') ||
        t.contains('home') ||
        t.contains('travel')) {
      return Icons.travel_explore_rounded;
    }
    if (t.contains('carte de visite') || t.contains('business')) {
      return Icons.badge_rounded;
    }
    if (t.contains('famille') ||
        t.contains('family') ||
        t.contains('montiers')) {
      return Icons.family_restroom_rounded;
    }
    return Icons.folder_rounded;
  }

  // --- e-mail export d’une rubrique ---
  Future<void> _sendRubriqueByEmail({
    required String rubriqueId,
    required String title,
  }) async {
    try {
      final md = await _service.exportRubriqueAsMarkdown(
        collection: widget.collectionName,
        rubriqueId: rubriqueId,
      );

      final pdf = pw.Document();
      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(24),
          build: (ctx) => [
            pw.Text(
              title.isEmpty ? 'Rubrique' : title,
              style: pw.TextStyle(
                fontSize: 20,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 16),
            pw.Text(md),
          ],
        ),
      );

      final dir = await getTemporaryDirectory();
      String safeTitle = title.trim().isEmpty ? 'rubrique' : title.trim();
      safeTitle =
          safeTitle.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');

      final file = File('${dir.path}/$safeTitle.pdf');
      await file.writeAsBytes(await pdf.save());

      final recent = await EmailService.instance.getRecentEmails();
      String selectedEmail = recent.isNotEmpty ? recent.first : '';

      final emailCtrl = TextEditingController(text: selectedEmail);
      final ok = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Envoyer par e-mail'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Choisis une adresse ou saisis-en une nouvelle :'),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                isExpanded: true,
                value: selectedEmail.isEmpty ? null : selectedEmail,
                hint: const Text('Adresses récentes'),
                items: recent
                    .map(
                      (e) => DropdownMenuItem(
                        value: e,
                        child: Text(e),
                      ),
                    )
                    .toList(),
                onChanged: (v) => emailCtrl.text = v ?? '',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: emailCtrl,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  labelText: 'Adresse e-mail',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Envoyer'),
            ),
          ],
        ),
      );

      if (ok != true) return;
      final to = emailCtrl.text.trim();
      if (to.isEmpty) return;

      await EmailService.instance.sendEmail(
        context: context,
        to: to,
        subject: 'Partage de rubrique : $title',
        body:
            'Bonjour,\n\nVous trouverez en pièce jointe la rubrique « $title » exportée depuis NotesAgenda (format PDF).\n\n--\nNotesAgenda',
        attachments: [file],
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur d’envoi : $e')),
      );
    }
  }

  // --- garde-barrière protection ---
  Future<bool> _ensureAuthToChangeProtection(String entityKey) async {
    final locked =
        await SecuritySettingsService.requiresAuthentication(entityKey);
    if (!locked) return true;

    bool ok = await BiometricHelper.authenticate(
      context: context,
      key: entityKey,
      alwaysRequireAuth: true,
    );
    if (!ok) {
      ok = await BiometricHelper.authenticate(
        context: context,
        key: entityKey,
        method: 'pin',
        alwaysRequireAuth: true,
      );
    }
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content:
              Text('Authentification requise pour modifier la protection.'),
        ),
      );
    }
    return ok;
  }

  // ======= LOGIQUE DE COPIE / COLLER D’UNE RUBRIQUE =======

  Future<void> _copyRubriqueFromTo({
    required String fromCollection,
    required String fromRubriqueId,
    required String toCollection,
    String? newTitle,
  }) async {
    final db = FirebaseFirestore.instance;

    String title = newTitle ?? 'Copie';
    if (newTitle == null) {
      final src =
          await db.collection(fromCollection).doc(fromRubriqueId).get();
      final m = src.data() as Map<String, dynamic>?;
      final base = (m?['title'] as String?) ?? 'Sans titre';
      title = '$base (copie)';
    }

    final newRubriqueRef = await db.collection(toCollection).add({
      'title': title,
      'archived': false,
      'deleted': false,
      'createdAt': FieldValue.serverTimestamp(),
    });

    final String fromPath = '$fromCollection/$fromRubriqueId/items';
    final String toPath = '$toCollection/${newRubriqueRef.id}/items';
    await _copyItemsRecursively(fromPath, toPath);
  }

  Future<void> _copyItemsRecursively(
    String fromItemsPath,
    String toItemsPath,
  ) async {
    final db = FirebaseFirestore.instance;

    final fromSnap = await db.collection(fromItemsPath).get();
    for (final doc in fromSnap.docs) {
      final data = Map<String, dynamic>.from(doc.data());
      data['createdAt'] = FieldValue.serverTimestamp();
      data['archived'] =
          (data['archived'] ?? false) == true ? true : false;
      data['deleted'] = false;

      final newItemRef = await db.collection(toItemsPath).add(data);

      if ((data['type'] as String?) == 'page') {
        final childFrom = '$fromItemsPath/${doc.id}/items';
        final childTo = '$toItemsPath/${newItemRef.id}/items';
        await _copyItemsRecursively(childFrom, childTo);
      }
    }
  }

  Future<void> _moveRubriqueWithTree({
    required String sourceCollection,
    required String rubriqueId,
    required String destCollection,
    String? destRubriqueId,
    String? destPageId,
  }) async {
    final db = FirebaseFirestore.instance;

    final srcRef = db.collection(sourceCollection).doc(rubriqueId);
    final srcSnap = await srcRef.get();
    if (!srcSnap.exists) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Rubrique source introuvable.')),
      );
      return;
    }

    final srcData =
        Map<String, dynamic>.from(srcSnap.data() as Map<String, dynamic>);
    final srcTitle = (srcData['title'] as String?) ?? 'Sans titre';

    srcData['archived'] =
        (srcData['archived'] ?? false) == true ? true : false;
    srcData['deleted'] = false;
    srcData['createdAt'] = FieldValue.serverTimestamp();

    // Déplacement à la racine d’une autre page
    if (destRubriqueId == null && (destPageId == null || destPageId.isEmpty)) {
      if (sourceCollection == destCollection) {
        return;
      }

      final newRubRef =
          await db.collection(destCollection).add(srcData);
      final fromItemsPath = '$sourceCollection/$rubriqueId/items';
      final toItemsPath = '$destCollection/${newRubRef.id}/items';
      await _copyItemsRecursively(fromItemsPath, toItemsPath);

      await srcRef.update({'deleted': true});
      return;
    }

    // Déplacement dans lui-même (interdit)
    if (destRubriqueId == rubriqueId &&
        sourceCollection == destCollection &&
        (destPageId == null || destPageId.isEmpty)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Impossible de déplacer un dossier dans lui-même.'),
        ),
      );
      return;
    }

    String destItemsPath;
    if (destPageId == null || destPageId.isEmpty) {
      destItemsPath = '$destCollection/$destRubriqueId/items';
    } else {
      destItemsPath =
          '$destCollection/$destRubriqueId/items/$destPageId/items';
    }

    final pageData = <String, dynamic>{
      'title': srcTitle,
      'content': '',
      'type': 'page',
      'archived': false,
      'deleted': false,
      'createdAt': FieldValue.serverTimestamp(),
    };

    final newPageRef =
        await db.collection(destItemsPath).add(pageData);

    final fromItemsPath = '$sourceCollection/$rubriqueId/items';
    final toItemsPath = '$destItemsPath/${newPageRef.id}/items';
    await _copyItemsRecursively(fromItemsPath, toItemsPath);

    await srcRef.update({'deleted': true});
  }

  Future<void> _swapRubriquesOrder(
    List<QueryDocumentSnapshot> docs,
    int i,
    int j,
  ) async {
    if (i < 0 || j < 0 || i >= docs.length || j >= docs.length) return;

    final col =
        FirebaseFirestore.instance.collection(widget.collectionName);
    final docA = docs[i];
    final docB = docs[j];

    final dataA = docA.data() as Map<String, dynamic>;
    final dataB = docB.data() as Map<String, dynamic>;

    final createdA = dataA['createdAt'];
    final createdB = dataB['createdAt'];

    final batch = FirebaseFirestore.instance.batch();
    batch.update(
      col.doc(docA.id),
      {'createdAt': createdB ?? FieldValue.serverTimestamp()},
    );
    batch.update(
      col.doc(docB.id),
      {'createdAt': createdA ?? FieldValue.serverTimestamp()},
    );
    await batch.commit();
  }

  @override
  Widget build(BuildContext context) {
    final base = _resolvedColor ?? widget.baseColor;
    final bgTop = base.withOpacity(0.12);
    final bgBottom = base.withOpacity(0.06);

    return Scaffold(
      appBar: NAAppBar(
        title: _pageTitle,
        backgroundColor: base,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Renommer le groupe',
            icon: const Icon(Icons.edit),
            onPressed: () async {
              final controller = TextEditingController(text: _pageTitle);
              final newTitle = await showDialog<String?>(
                context: context,
                builder: (_) => AlertDialog(
                  title: const Text('Renommer la page'),
                  content: TextField(
                    controller: controller,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Annuler'),
                    ),
                    ElevatedButton(
                      onPressed: () => Navigator.pop(
                        context,
                        controller.text.trim(),
                      ),
                      child: const Text('Enregistrer'),
                    ),
                  ],
                ),
              );
              if (newTitle != null && newTitle.isNotEmpty) {
                setState(() => _pageTitle = newTitle);
                await _service.updateLabel(
                  widget.collectionName,
                  newTitle,
                );
              }
            },
          ),
          IconButton(
            tooltip: _viewMode == RubriquesViewMode.grid
                ? 'Mode liste'
                : 'Mode icônes',
            icon: Icon(
              _viewMode == RubriquesViewMode.grid
                  ? Icons.view_list_rounded
                  : Icons.grid_view_rounded,
            ),
            onPressed: _toggleViewMode,
          ),
        ]
      ),
      body: _buildBody(base, bgTop, bgBottom, _layoutMode, _viewMode),
      floatingActionButton: FloatingActionButton(
        backgroundColor: base,
        onPressed: () {
          if (_isRootCollection()) {
            _showCreateMenuForRoot();
          } else {
            _addRubrique();
          }
        },
        child: const Icon(Icons.add, color: Colors.white),
      ),
    );
  }

  Widget _buildBody(
    Color base,
    Color bgTop,
    Color bgBottom,
    RubriquesLayoutMode mode,
    RubriquesViewMode viewMode,
  ) {
    return Container(
      decoration: mode == RubriquesLayoutMode.tiles
          ? BoxDecoration(
              gradient: LinearGradient(
                colors: [bgTop, bgBottom],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            )
          : const BoxDecoration(
              color: Color(0xFFF3F3F3),
            ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance
                .collection(widget.collectionName)
                .where('deleted', isEqualTo: false)
                .where('archived', isEqualTo: false)
                .orderBy('createdAt', descending: false)
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                  child: CircularProgressIndicator(),
                );
              }
              if (snapshot.hasError) {
                return Center(
                  child: Text('Erreur : ${snapshot.error}'),
                );
              }
              
              final docs = snapshot.data?.docs ?? [];
              if (docs.isEmpty) {
                return const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.dashboard_customize_rounded,
                        size: 64,
                        color: Colors.black45,
                      ),
                      SizedBox(height: 12),
                      Text(
                        'Aucune rubrique',
                        style: TextStyle(color: Colors.black54),
                      ),
                      SizedBox(height: 8),
                      Text(
                        'Ajoute tes rubriques avec le bouton +',
                        style: TextStyle(color: Colors.black38),
                      ),
                    ],
                  ),
                );
              }

              // 🔀 Choix entre mode liste et mode icônes
              if (viewMode == RubriquesViewMode.list) {
                // Arrangement LISTE : une rubrique par ligne
                if (mode == RubriquesLayoutMode.explorer) {
                  // Mode Explorer : style "Windows" (fond clair, icône colorée à gauche)
                  return ListView.separated(
                    itemCount: docs.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final d = docs[index];
                      final rubriqueId = d.id;
                      final data = d.data() as Map<String, dynamic>;
                      final title = (data['title'] as String?) ?? 'Sans titre';
                      final icon = _iconForRubrique(title);

                      return _ExplorerRubriqueTile(
                        title: title,
                        icon: icon,
                        color: base,
                        onTap: () async {
                          final key = 'rub:${widget.collectionName}/$rubriqueId';
                          final requires =
                              await SecuritySettingsService.requiresAuthentication(key);
                          if (requires) {
                            final ok = await BiometricHelper.authenticate(
                              context: context,
                              key: key,
                            );
                            if (!ok) return;
                          }

                          if (!context.mounted) return;
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => RubriqueItemsListPage(
                                parentCollection: widget.collectionName,
                                rubriqueId: rubriqueId,
                                rubriqueTitle: title,
                                baseColor: base,
                              ),
                            ),
                          );
                        },
                        onMenuSelected: (value) async {
                          await _onRubriqueMenuSelected(
                            value: value,
                            docs: docs,
                            index: index,
                            rubriqueId: rubriqueId,
                            title: title,
                          );
                        },
                      );
                    },
                  );
                } else {
                  // Mode "icônes chatoyantes" : même tuile qu'en grille,
                  // mais rangée en liste (une tuile sous l'autre)
                  return ListView.separated(
                    itemCount: docs.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final d = docs[index];
                      final rubriqueId = d.id;
                      final data = d.data() as Map<String, dynamic>;
                      final title = (data['title'] as String?) ?? 'Sans titre';
                      final icon = _iconForRubrique(title);

                      return _RubriqueSquareTile(
                        title: title,
                        icon: icon,
                        color: base,
                        onTap: () async {
                          final key = 'rub:${widget.collectionName}/$rubriqueId';
                          final requires =
                              await SecuritySettingsService.requiresAuthentication(key);
                          if (requires) {
                            final ok = await BiometricHelper.authenticate(
                              context: context,
                              key: key,
                            );
                            if (!ok) return;
                          }

                          if (!context.mounted) return;
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => RubriqueItemsListPage(
                                parentCollection: widget.collectionName,
                                rubriqueId: rubriqueId,
                                rubriqueTitle: title,
                                baseColor: base,
                              ),
                            ),
                          );
                        },
                        onMenuSelected: (value) async {
                          await _onRubriqueMenuSelected(
                            value: value,
                            docs: docs,
                            index: index,
                            rubriqueId: rubriqueId,
                            title: title,
                          );
                        },
                      );
                    },
                  );
                }
              }

              // Mode ICÔNES : grille; texte toujours sous l’icône
return LayoutBuilder(
                builder: (context, constraints) {
                  const minTile = 140.0;
                  final crossAxisCount =
                      (constraints.maxWidth / minTile).floor().clamp(2, 6);

                  return GridView.builder(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: crossAxisCount,
                      mainAxisSpacing: 16,
                      crossAxisSpacing: 16,
                      childAspectRatio: 1,
                    ),
                    itemCount: docs.length,
                    itemBuilder: (context, index) {
                      final d = docs[index];
                      final rubriqueId = d.id;
                      final data = d.data() as Map<String, dynamic>;
                      final title =
                          (data['title'] as String?) ?? 'Sans titre';
                      final icon = _iconForRubrique(title);

                      return _RubriqueSquareTile(
                        title: title,
                        icon: icon,
                        color: base,
                        onTap: () async {
                          final key =
                              'rub:${widget.collectionName}/$rubriqueId';
                          final requires =
                              await SecuritySettingsService
                                  .requiresAuthentication(key);
                          if (requires) {
                            final ok =
                                await BiometricHelper.authenticate(
                              context: context,
                              key: key,
                            );
                            if (!ok) return;
                          }

                          if (!context.mounted) return;
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => RubriqueItemsListPage(
                                parentCollection: widget.collectionName,
                                rubriqueId: rubriqueId,
                                rubriqueTitle: title,
                                baseColor: base,
                              ),
                            ),
                          );
                        },
                        onMenuSelected: (value) async {
                          await _onRubriqueMenuSelected(
                            value: value,
                            docs: docs,
                            index: index,
                            rubriqueId: rubriqueId,
                            title: title,
                          );
                        },
                      );
                    },
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _onRubriqueMenuSelected({
    required String value,
    required List<QueryDocumentSnapshot> docs,
    required int index,
    required String rubriqueId,
    required String title,
  }) async {
    if (value == 'edit') {
      final controller = TextEditingController(text: title);
      final newTitle = await showDialog<String>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Renommer le dossier'),
          content: TextField(
            controller: controller,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              labelText: 'Nouveau titre',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(context, controller.text.trim()),
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      );
      if (newTitle != null && newTitle.trim().isNotEmpty) {
        await FirebaseFirestore.instance
            .collection(widget.collectionName)
            .doc(rubriqueId)
            .update({
          'title': newTitle.trim(),
        });
      }
    } else if (value == 'up') {
      if (index <= 0) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Déjà en haut.'),
          ),
        );
        return;
      }
      await _swapRubriquesOrder(
        docs,
        index,
        index - 1,
      );
    } else if (value == 'down') {
      if (index >= docs.length - 1) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Déjà en bas.'),
          ),
        );
        return;
      }
      await _swapRubriquesOrder(
        docs,
        index,
        index + 1,
      );
    } else if (value == 'move') {
      final dest = await _askMoveDestination(context);
      if (dest == null) return;

      String destKey;
      if (dest['pageId'] != null && (dest['pageId'] ?? '').isNotEmpty) {
        destKey = 'rub:${dest['collection']}/${dest['rubriqueId']}';
      } else if (dest['rubriqueId'] != null &&
          (dest['rubriqueId'] ?? '').isNotEmpty) {
        destKey = 'rub:${dest['collection']}/${dest['rubriqueId']}';
      } else {
        destKey = 'page_${dest['collection']}';
      }
      final protectDest =
          await SecuritySettingsService.requiresAuthentication(destKey);
      if (protectDest) {
        final ok = await BiometricHelper.authenticate(
          context: context,
          key: destKey,
        );
        if (!ok) return;
      }

      await _moveRubriqueWithTree(
        sourceCollection: widget.collectionName,
        rubriqueId: rubriqueId,
        destCollection: dest['collection']!,
        destRubriqueId: dest['rubriqueId'],
        destPageId: dest['pageId'],
      );

      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Rubrique déplacée.'),
        ),
      );
    } else if (value == 'copy') {
      _NaClipboard.setRubrique(
        collection: widget.collectionName,
        id: rubriqueId,
        title: title,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Rubrique copiée : "$title". Ouvre une page et choisis Coller.',
          ),
        ),
      );
    } else if (value == 'paste') {
      if (!_NaClipboard.hasRubrique) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Rien à coller. Utilise d’abord “Copier”.',
            ),
          ),
        );
        return;
      }
      await _copyRubriqueFromTo(
        fromCollection: _NaClipboard.rubCollection!,
        fromRubriqueId: _NaClipboard.rubId!,
        toCollection: widget.collectionName,
        newTitle:
            '${_NaClipboard.rubTitle ?? "Sans titre"} (copie)',
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Rubrique collée.'),
        ),
      );
    } else if (value == 'protect') {
      final key = 'rub:${widget.collectionName}/$rubriqueId';
      if (!await _ensureAuthToChangeProtection(key)) return;
      if (!context.mounted) return;
      await showDialog(
        context: context,
        builder: (_) => ProtectDialog(entityKey: key),
      );
    } else if (value == 'send_mail') {
      await _sendRubriqueByEmail(
        rubriqueId: rubriqueId,
        title: title,
      );
    } else if (value == 'archive') {
      await _service.archiveRubrique(
        widget.collectionName,
        rubriqueId,
      );
    } else if (value == 'delete') {
      final ok = await showDialog<bool>(
            context: context,
            builder: (_) => AlertDialog(
              title: const Text(
                'Supprimer le dossier ?',
              ),
              content: const Text(
                'Le dossier sera déplacé dans la Corbeille.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(
                    context,
                    false,
                  ),
                  child: const Text('Annuler'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(
                    context,
                    true,
                  ),
                  child: const Text('Supprimer'),
                ),
              ],
            ),
          ) ??
          false;
      if (!ok) return;
      await _service.softDeleteRubrique(
        widget.collectionName,
        rubriqueId,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Dossier envoyé dans la Corbeille.',
          ),
        ),
      );
    }
  }

  
  Future<Map<String, String?>?> _askMoveDestination(
      BuildContext context) async {
    String? selectedCollection;
    String? selectedRubriqueId;
    String? selectedPageId;
    List<Map<String, String>> rubriques = [];
    List<Map<String, String>> pages = [];

    final topPages = await _loadFixedTopLevelPagesUsingLabelsExact();
    if (topPages.isEmpty) {
      if (!mounted) return null;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Aucune page 1–10 trouvée.'),
        ),
      );
      return null;
    }

    return showDialog<Map<String, String?>?>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setSB) => AlertDialog(
          title: const Text('Déplacer vers…'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Page (1–10)',
                    border: OutlineInputBorder(),
                  ),
                  value: selectedCollection,
                  items: topPages
                      .map(
                        (p) => DropdownMenuItem(
                          value: p['id'],
                          child: Text(p['label'] ?? p['id']!),
                        ),
                      )
                      .toList(),
                  onChanged: (v) async {
                    setSB(() {
                      selectedCollection = v;
                      selectedRubriqueId = null;
                      selectedPageId = null;
                      rubriques = [];
                      pages = [];
                    });
                    if (v != null) {
                      rubriques = await _loadRubriques(v);
                      setSB(() {});
                    }
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Dossier (optionnel)',
                    border: OutlineInputBorder(),
                  ),
                  value: selectedRubriqueId,
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('— À la racine de la page —'),
                    ),
                    ...rubriques.map(
                      (r) => DropdownMenuItem(
                        value: r['id'],
                        child: Text(r['title']!),
                      ),
                    ),
                  ],
                  onChanged: (v) async {
                    setSB(() {
                      selectedRubriqueId = v;
                      selectedPageId = null;
                      pages = [];
                    });
                    if (v != null && selectedCollection != null) {
                      pages = await _loadSubfolders(selectedCollection!, v);
                      setSB(() {});
                    }
                  },
                ),
                const SizedBox(height: 12),
                if (selectedRubriqueId != null)
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Sous-dossier (optionnel)',
                      border: OutlineInputBorder(),
                    ),
                    value: selectedPageId,
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: Text(
                          '— Aucun (placer directement dans le dossier) —',
                        ),
                      ),
                      ...pages.map(
                        (p) => DropdownMenuItem(
                          value: p['id'],
                          child: Text(p['title']!),
                        ),
                      ),
                    ],
                    onChanged: (v) => setSB(() => selectedPageId = v),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, null),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: selectedCollection == null
                  ? null
                  : () => Navigator.pop<Map<String, String?>>(
                        context,
                        {
                          'collection': selectedCollection,
                          'rubriqueId': selectedRubriqueId,
                          'pageId': selectedPageId,
                        },
                      ),
              child: const Text('Déplacer'),
            ),
          ],
        ),
      ),
    );
  }

  Future<List<Map<String, String>>> _loadFixedTopLevelPagesUsingLabelsExact() async {
    return await FirestoreService().fixedPages1to10WithLabels();
  }

  Future<List<Map<String, String>>> _loadRubriques(
      String collectionName) async {
    final q = await FirebaseFirestore.instance
        .collection(collectionName)
        .where('deleted', isEqualTo: false)
        .where('archived', isEqualTo: false)
        .orderBy('createdAt', descending: false)
        .get();

    return q.docs.map((d) {
      final m = d.data();
      final title = (m['title'] as String?) ?? 'Sans titre';
      return {'id': d.id, 'title': title};
    }).toList();
  }

  Future<List<Map<String, String>>> _loadSubfolders(
    String collection,
    String rubriqueId,
  ) async {
    final qs = await FirebaseFirestore.instance
        .collection('$collection/$rubriqueId/items')
        .where('type', isEqualTo: 'page')
        .where('deleted', isEqualTo: false)
        .where('archived', isEqualTo: false)
        .orderBy('createdAt', descending: true)
        .limit(500)
        .get();
    return qs.docs.map((d) {
      final m = d.data();
      return {
        'id': d.id,
        'title': (m['title'] as String?) ?? 'Sans titre',
      };
    }).toList();
  }
}

class _RubriqueSquareTile extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final void Function(String value) onMenuSelected;

  const _RubriqueSquareTile({
    required this.title,
    required this.icon,
    required this.color,
    required this.onTap,
    required this.onMenuSelected,
  });

  @override
  Widget build(BuildContext context) {
    final gradient = LinearGradient(
      colors: [color.withOpacity(0.92), color.withOpacity(0.65)],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    );

    final isSmallScreen = MediaQuery.of(context).size.width < 600;
    final displayTitle =
        isSmallScreen ? title.replaceAll(RegExp(r'\s*-\s*'), '\n') : title;

    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Ink(
        decoration: BoxDecoration(
          gradient: gradient,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.12),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned(
              right: 4,
              top: 4,
              child: PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert, color: Colors.white),
                onSelected: onMenuSelected,
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Modifier')),
                  PopupMenuItem(value: 'up', child: Text('Monter')),
                  PopupMenuItem(value: 'down', child: Text('Descendre')),
                  PopupMenuItem(value: 'move', child: Text('Déplacer')),
                  PopupMenuItem(value: 'copy', child: Text('Copier')),
                  PopupMenuItem(value: 'paste', child: Text('Coller')),
                  PopupMenuItem(value: 'protect', child: Text('Protéger…')),
                  PopupMenuItem(value: 'send_mail', child: Text('Envoyer par mail')),
                  PopupMenuItem(value: 'archive', child: Text('Archiver')),
                  PopupMenuItem(value: 'delete', child: Text('Mettre à la corbeille')),
                ],
              ),
            ),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: isSmallScreen ? 56 : 64,
                    height: isSmallScreen ? 56 : 64,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.18),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(
                      icon,
                      size: isSmallScreen ? 32 : 36,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12.0,
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.35),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        displayTitle,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: isSmallScreen ? 14 : 16,
                          height: 1.2,
                          shadows: const [
                            Shadow(
                              color: Colors.black26,
                              blurRadius: 2,
                              offset: Offset(0, 1),
                            ),
                          ],
                        ),
                      ),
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

class _ExplorerRubriqueTile extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final void Function(String value) onMenuSelected;

  const _ExplorerRubriqueTile({
    required this.title,
    required this.icon,
    required this.color,
    required this.onTap,
    required this.onMenuSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: const BoxDecoration(
            border: Border(
              bottom: BorderSide(color: Color(0xFFE0E0E0)),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: color.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 20, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert, size: 20),
                onSelected: onMenuSelected,
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Modifier')),
                  PopupMenuItem(value: 'up', child: Text('Monter')),
                  PopupMenuItem(value: 'down', child: Text('Descendre')),
                  PopupMenuItem(value: 'move', child: Text('Déplacer')),
                  PopupMenuItem(value: 'copy', child: Text('Copier')),
                  PopupMenuItem(value: 'paste', child: Text('Coller')),
                  PopupMenuItem(value: 'protect', child: Text('Protéger…')),
                  PopupMenuItem(value: 'send_mail', child: Text('Envoyer par mail')),
                  PopupMenuItem(value: 'archive', child: Text('Archiver')),
                  PopupMenuItem(value: 'delete', child: Text('Mettre à la corbeille')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
