import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:provider/provider.dart';

import '../services/firestore_service.dart';
import '../services/email_service.dart';
import '../widgets/app_action_menu.dart';
import '../widgets/na_app_bar.dart';
import '../widgets/entity_auth.dart';
import '../services/security_service.dart';
import '../providers/layout_mode_provider.dart';
import 'note_edit_screen.dart';
import 'note_read_screen.dart';
import 'hse/near_miss_form_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

// === AJOUTS existants ===
import 'pdca_screen.dart';
import 'grid_notepad_screen.dart';
import 'polycompetence_screen.dart' as rh;
import 'planning_screen.dart';
import 'conges_screen.dart';
import 'demande_conges_screen.dart';
import 'table_sheet_screen.dart';

// ✅ AJOUT Assistant : sheet + moteurs (CSV local -> SQLite)
import '../assistant_manager_module.dart';

/// Presse-papiers interne pour COPIER/COLLER d’items (sous-rubriques/pages)
class _NaClipboardItem {
  static String? collection;
  static String? rubriqueId;
  static String? itemId;
  static String? title;
  static String? type;

  static bool get hasItem => collection != null && rubriqueId != null && itemId != null;
  static void setItem({
    required String col,
    required String rub,
    required String id,
    required String itemTitle,
    required String itemType,
  }) {
    collection = col;
    rubriqueId = rub;
    itemId = id;
    title = itemTitle;
    type = itemType;
  }

  static void clear() {
    collection = null;
    rubriqueId = null;
    itemId = null;
    title = null;
    type = null;
  }
}


enum RubriqueLayoutMode { tiles, explorer }

/// Compatibility helper (et corrige le bug : sous-dossiers qui ne calmly pas le bon mode).
///
/// Historiquement tu avais une clé `rub_layout_mode` ici.
/// On aligne tout sur `homeLayoutMode`.
Future<RubriqueLayoutMode> loadRubriqueLayoutMode() async {
  final prefs = await SharedPreferences.getInstance();
  final index = prefs.getInt('homeLayoutMode') ?? 0;
  return index == 1 ? RubriqueLayoutMode.explorer : RubriqueLayoutMode.tiles;
}


class RubriqueItemsListPage extends StatelessWidget {
  final String parentCollection;
  final String rubriqueId;
  final String rubriqueTitle;
  final Color baseColor;
  final bool preAuthenticated;

  const RubriqueItemsListPage({
    super.key,
    required this.parentCollection,
    required this.rubriqueId,
    required this.rubriqueTitle,
    required this.baseColor,
    this.preAuthenticated = false,
  });

  Future<void> _addFolder(BuildContext context) async {
    final titleCtrl = TextEditingController();
    final contentCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Nouveau dossier'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              style: const TextStyle(fontSize: 20),
              decoration: const InputDecoration(labelText: 'Titre', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: contentCtrl,
              style: const TextStyle(fontSize: 20),
              maxLines: 4,
              decoration: const InputDecoration(
                  labelText: 'Contenu (optionnel)', border: OutlineInputBorder()),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Créer')),
        ],
      ),
    );
    if (ok == true) {
      await FirestoreService().addItemToRubrique(
        parentCollection: parentCollection,
        rubriqueId: rubriqueId,
        title: titleCtrl.text.trim(),
        content: contentCtrl.text.trim(),
      );

      final col = FirebaseFirestore.instance.collection('$parentCollection/$rubriqueId/items');
      final q = await col
          .where('title', isEqualTo: titleCtrl.text.trim())
          .orderBy('createdAt', descending: true)
          .limit(1)
          .get();
      if (q.docs.isNotEmpty) {
        await q.docs.first.reference.set({'type': 'page'}, SetOptions(merge: true));
      }
    }
  }

  Future<void> _addInlineText(BuildContext context) async {
    final col = FirebaseFirestore.instance.collection('$parentCollection/$rubriqueId/items');
    final ref = await col.add({
      'title': '',
      'content': '',
      'type': 'inline',
      'deleted': false,
      'archived': false,
      'createdAt': FieldValue.serverTimestamp(),
    });

    if (context.mounted) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => FullScreenTextEditor(
            docRef: ref,
            baseColor: baseColor,
            onArchive: () async {
              await FirestoreService().archiveItemInRubrique(
                parentCollection: parentCollection,
                rubriqueId: rubriqueId,
                itemId: ref.id,
              );
            },
            onDelete: () async {
              await FirestoreService().softDeleteItemInRubrique(
                parentCollection: parentCollection,
                rubriqueId: rubriqueId,
                itemId: ref.id,
              );
            },
            onConvertToFolder: () async {
              await ref.update({'type': 'page', 'title': 'Sans titre'});
            },
          ),
        ),
      );
    }
  }

  // === PDCA ===
  Future<void> _addPdca(BuildContext context) async {
    final col = FirebaseFirestore.instance.collection('$parentCollection/$rubriqueId/items');
    final ref = await col.add({
      'title': 'PDCA',
      'type': 'pdca',
      'deleted': false,
      'archived': false,
      'createdAt': FieldValue.serverTimestamp(),
      'rows': [
        {'text': '', 'date': null, 'done': false},
      ],
    });
    if (!context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => PdcaScreen(docRef: ref, baseColor: baseColor)),
    );
  }

  // === Tableau ===
  Future<void> _addTable(BuildContext context) async {
    final col =
        FirebaseFirestore.instance.collection('$parentCollection/$rubriqueId/items');
    try {
      final ref = await col.add({
        'title': 'Tableau',
        'type': 'table',
        'deleted': false,
        'archived': false,
        'createdAt': FieldValue.serverTimestamp(),
        // ✅ Firestore n'accepte pas les tableaux imbriqués (List<List<...>>).
        // On stocke donc une liste de maps: { "cells": [ ... ] }
        'rows': [
          {'cells': ['', '', '']},
          {'cells': ['', '', '']},
          {'cells': ['', '', '']},
        ],
      });

      if (!context.mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => TableSheetScreen(
            docRef: ref as DocumentReference<Map<String, dynamic>>,
            baseColor: baseColor,
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Erreur lors de la création du tableau : $e")),
      );
    }
  }


  // === Quadrillage ===
  Future<void> _addGrid(BuildContext context) async {
    final col = FirebaseFirestore.instance.collection('$parentCollection/$rubriqueId/items');
    final ref = await col.add({
      'title': 'Quadrillage',
      'type': 'grid',
      'deleted': false,
      'archived': false,
      'createdAt': FieldValue.serverTimestamp(),
      'gridSize': 32,
      'content': '',
    });
    if (!context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => GridNotepadScreen(docRef: ref, baseColor: baseColor)),
    );
  }

  // === Planning ===
  Future<void> _addPlanning(BuildContext context) async {
    final col = FirebaseFirestore.instance.collection('$parentCollection/$rubriqueId/items');
    final ref = await col.add({
      'title': 'Planning',
      'type': 'planning',
      'deleted': false,
      'archived': false,
      'createdAt': FieldValue.serverTimestamp(),
    });
    if (!context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => PlanningScreen(docRef: ref, baseColor: baseColor)),
    );
  }

  // === Planning congés ===
  Future<void> _addConges(BuildContext context) async {
    final col = FirebaseFirestore.instance.collection('$parentCollection/$rubriqueId/items');
    final ref = await col.add({
      'title': 'Congés',
      'type': 'conges',
      'deleted': false,
      'archived': false,
      'createdAt': FieldValue.serverTimestamp(),
    });
    if (!context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CongesScreen(
          docRef: ref,
          baseColor: baseColor,
        ),
      ),
    );
  }

  // === Demande de congés ===
  Future<void> _addDemandeConges(BuildContext context) async {
    final col = FirebaseFirestore.instance.collection('$parentCollection/$rubriqueId/items');
    final ref = await col.add({
      'title': 'Demande de congés',
      'type': 'demande_conges',
      'deleted': false,
      'archived': false,
      'createdAt': FieldValue.serverTimestamp(),
    });
    if (!context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DemandeCongesScreen(
          docRef: ref,
          baseColor: baseColor,
        ),
      ),
    );
  }

  // === Grille de polycompétence ===
  Future<void> _addPolycompetence(BuildContext context) async {
    final col = FirebaseFirestore.instance.collection('$parentCollection/$rubriqueId/items');
    final ref = await col.add({
      'title': 'Grille polycompétence',
      'type': 'polycompetence',
      'deleted': false,
      'archived': false,
      'createdAt': FieldValue.serverTimestamp(),
    });
    if (!context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => rh.PolyCompetenceScreen(
          docRef: ref,
          color: baseColor,
        ),
      ),
    );
  }

  // Menu + (items sans "Règlement / Situation managériale")
  Future<void> _createPageAndOpenEditor(BuildContext context, String title) async {
    final col = FirebaseFirestore.instance.collection('$parentCollection/$rubriqueId/items');
    final ref = await col.add({
      'title': title,
      'content': '',
      'type': 'page',
      'deleted': false,
      'archived': false,
      'createdAt': FieldValue.serverTimestamp(),
    });

    if (!context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => NoteEditScreen(
          initialTitle: title,
          initialContent: '',
          baseColor: baseColor,
          onSave: (newTitle, newContent) async {
            await FirestoreService().updateItemInRubrique(
              parentCollection: parentCollection,
              rubriqueId: rubriqueId,
              itemId: ref.id,
              newTitle: newTitle,
              newContent: newContent,
            );
          },
        ),
      ),
    );
  }

  Future<String?> _promptForText(BuildContext context,
      {required String title, String? hint, String? initialValue}) async {
    final ctrl = TextEditingController(text: initialValue ?? '');
    return showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          decoration: InputDecoration(hintText: hint ?? ''),
          autofocus: true,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
          ElevatedButton(onPressed: () => Navigator.pop(context, ctrl.text.trim()),
              child: const Text('OK')),
        ],
      ),
    );
  }

  void _showRhMenu(BuildContext context) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.calendar_month),
              title: const Text('Planning'),
              onTap: () {
                Navigator.pop(context);
                _addPlanning(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.grid_3x3_rounded),
              title: const Text('Grille polycompétence'),
              onTap: () async {
                Navigator.pop(context);
                await _addPolycompetence(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.beach_access_rounded),
              title: const Text('Congés'),
              onTap: () async {
                Navigator.pop(context);
                await _addConges(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.assignment_turned_in_rounded),
              title: const Text('Demande de congés'),
              onTap: () async {
                Navigator.pop(context);
                await _addDemandeConges(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.warning_amber_rounded),
              title: const Text('Précurseurs conflits'),
              onTap: () async {
                Navigator.pop(context);
                await _createPageAndOpenEditor(context, 'Précurseurs conflits');
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showHseAuditSecuSubmenu(BuildContext context) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Wrap(
          children: List.generate(10, (i) => i + 1)
              .map((n) => ListTile(
                    leading: const Icon(Icons.shield_rounded),
                    title: Text('Formulaire sécu poste $n'),
                    onTap: () async {
                      Navigator.pop(context);
                      final label = await _promptForText(
                        context,
                        title: 'Libellé du poste $n',
                        hint: 'ex: Emballage / Presse',
                        initialValue: 'Poste $n',
                      );
                      if (label == null || label.isEmpty) return;
                      await _createPageAndOpenEditor(context, 'Formulaire sécu $label');
                    },
                  ))
              .toList(),
        ),
      ),
    );
  }

  void _showHseMenu(BuildContext context) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.assignment_turned_in_rounded),
              title: const Text('Formulaire RPS'),
              onTap: () async {
                Navigator.pop(context);
                await _createPageAndOpenEditor(context, 'Formulaire RPS');
              },
            ),
            ListTile(
              leading: const Icon(Icons.accessibility_new_rounded),
              title: const Text('Formulaire TMS'),
              onTap: () async {
                Navigator.pop(context);
                await _createPageAndOpenEditor(context, 'Formulaire TMS');
              },
            ),
            ListTile(
              leading: const Icon(Icons.school_rounded),
              title: const Text('Formation sécurité'),
              onTap: () async {
                Navigator.pop(context);
                await _createPageAndOpenEditor(context, 'Formation sécurité');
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
                    'parentCollection': parentCollection,
                    'rubriqueId': rubriqueId,
                    'baseColor': baseColor,
                  },
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.playlist_add_check_circle_rounded),
              title: const Text('Formulaire Audits sécurité'),
              onTap: () {
                Navigator.pop(context);
                _showHseAuditSecuSubmenu(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showAuditsPostesMenu(BuildContext context) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Wrap(
          children: List.generate(10, (i) => i + 1)
              .map((n) => ListTile(
                    leading: const Icon(Icons.fact_check_rounded),
                    title: Text('Formulaire audit poste $n'),
                    onTap: () async {
                      Navigator.pop(context);
                      final label = await _promptForText(
                        context,
                        title: 'Libellé du poste $n',
                        hint: 'ex: Découpe / Finition',
                        initialValue: 'Poste $n',
                      );
                      if (label == null || label.isEmpty) return;
                      await _createPageAndOpenEditor(context, 'Formulaire audit $label');
                    },
                  ))
              .toList(),
        ),
      ),
    );
  }

  void _showAddMenu(BuildContext context) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.create_new_folder_outlined),
              title: const Text('Créer un dossier'),
              onTap: () {
                Navigator.pop(context);
                _addFolder(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.notes_outlined),
              title: const Text('Ajouter du texte libre (plein écran)'),
              onTap: () {
                Navigator.pop(context);
                _addInlineText(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.checklist_rounded),
              title: const Text('PDCA'),
              onTap: () {
                Navigator.pop(context);
                _addPdca(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.table_chart_rounded),
              title: const Text('Tableau'),
              onTap: () {
                Navigator.pop(context);
                _addTable(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.grid_on_rounded),
              title: const Text('Quadrillage'),
              onTap: () {
                Navigator.pop(context);
                _addGrid(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.calendar_month),
              title: const Text('Planning'),
              onTap: () {
                Navigator.pop(context);
                _addPlanning(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.badge_rounded),
              title: const Text('RH'),
              onTap: () {
                Navigator.pop(context);
                _showRhMenu(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.health_and_safety_rounded),
              title: const Text('HSE'),
              onTap: () {
                Navigator.pop(context);
                _showHseMenu(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.assignment_turned_in_rounded),
              title: const Text('Audits aux postes'),
              onTap: () {
                Navigator.pop(context);
                _showAuditsPostesMenu(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  IconData _iconForItem(Map<String, dynamic> data) {
    final title = (data['title'] as String? ?? '').toLowerCase();
    if (data['type'] == 'inline') return Icons.notes_rounded;
    if (data['type'] == 'pdca') return Icons.checklist_rounded;
    if (data['type'] == 'table') return Icons.table_chart_rounded;
    if (data['type'] == 'grid') return Icons.grid_on_rounded;
    if (data['type'] == 'planning') return Icons.calendar_month;
    if (data['type'] == 'conges') return Icons.beach_access_rounded;
    if (data['type'] == 'demande_conges') return Icons.assignment_turned_in_rounded;
    if (data['type'] == 'polycompetence') return Icons.grid_3x3_rounded;
    if (title.contains('mdp') ||
        title.contains('mot de passe') ||
        title.contains('password')) return Icons.vpn_key_rounded;
    if (title.contains('lien') || title.contains('url')) return Icons.link_rounded;
    if (title.contains('tâche') ||
        title.contains('todo') ||
        title.contains('à faire')) return Icons.checklist_rounded;
    return Icons.description_rounded;
  }

  Future<String?> _pickModeDialog(BuildContext context, {required bool allowInherit}) async {
    String mode = allowInherit ? 'inherit' : 'none';
    return showDialog<String>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (_, setSB) => AlertDialog(
          title: const Text('Protection'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (allowInherit)
                RadioListTile(
                  value: 'inherit',
                  groupValue: mode,
                  onChanged: (v) => setSB(() => mode = v.toString()),
                  title: const Text('Hériter de la rubrique'),
                ),
              RadioListTile(
                value: 'none',
                groupValue: mode,
                onChanged: (v) => setSB(() => mode = v.toString()),
                title: const Text('Aucune'),
              ),
              RadioListTile(
                value: 'biometric',
                groupValue: mode,
                onChanged: (v) => setSB(() => mode = v.toString()),
                title: const Text('Biométrie'),
              ),
              RadioListTile(
                value: 'pin',
                groupValue: mode,
                onChanged: (v) => setSB(() => mode = v.toString()),
                title: const Text('PIN'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(context, mode),
                child: const Text('Valider')),
          ],
        ),
      ),
    );
  }

  Future<void> _sendItemByEmail({
    required BuildContext context,
    required String title,
    required String type,
    required Map<String, dynamic> data,
  }) async {
    try {
      final buffer = StringBuffer();

      final effectiveTitle = title.isEmpty ? 'Note' : title;
      buffer.writeln('# $effectiveTitle');
      buffer.writeln();

      if (type == 'pdca') {
        final rowsRaw = data['rows'];
        final rows = (rowsRaw is List) ? rowsRaw : const [];

        if (rows.isEmpty) {
          buffer.writeln('_Aucune ligne PDCA._');
        } else {
          for (var i = 0; i < rows.length; i++) {
            final row = rows[i];
            if (row is! Map) continue;

            final text = (row['text'] as String?) ?? '';
            final done = (row['done'] as bool?) ?? false;
            final date = row['date'];

            var line = '- [${done ? 'x' : ' '}]';
            if (text.isNotEmpty) {
              line += ' $text';
            }
            if (date != null) {
              String dateStr;
              if (date is Timestamp) {
                final dt = date.toDate();
                final d = dt.day.toString().padLeft(2, '0');
                final m = dt.month.toString().padLeft(2, '0');
                final y = dt.year.toString();
                dateStr = '$d/$m/$y';
              } else if (date is DateTime) {
                final d = date.day.toString().padLeft(2, '0');
                final m = date.month.toString().padLeft(2, '0');
                final y = date.year.toString();
                dateStr = '$d/$m/$y';
              } else {
                dateStr = date.toString();
              }
              line += ' ($dateStr)';
            }
            buffer.writeln(line);
          }
        }
      } else if (type == 'table') {
        final rowsRaw = data['rows'];
        final rows = (rowsRaw is List) ? rowsRaw : const [];
        if (rows.isEmpty) {
          buffer.writeln('_Tableau vide._');
        } else {
          int maxCols = 0;
          for (final r in rows) {
            if (r is List && r.length > maxCols) maxCols = r.length;
          }
          if (maxCols == 0) {
            buffer.writeln('_Tableau vide._');
          } else {
            List<String> header = [];
            final firstRow = rows.first;
            if (firstRow is List) {
              for (int c = 0; c < maxCols; c++) {
                final cell = c < firstRow.length ? (firstRow[c]?.toString() ?? '') : '';
                header.add(cell.isEmpty ? 'Col ${c + 1}' : cell);
              }
            } else {
              header = List.generate(maxCols, (i) => 'Col ${i + 1}');
            }
            buffer.writeln('| ${header.join(' | ')} |');
            buffer.writeln('| ${List.filled(maxCols, '---').join(' | ')} |');
            for (int r = 1; r < rows.length; r++) {
              final row = rows[r];
              if (row is! List) continue;
              final cells = <String>[];
              for (int c = 0; c < maxCols; c++) {
                final cell = c < row.length ? (row[c]?.toString() ?? '') : '';
                cells.add(cell);
              }
              buffer.writeln('| ${cells.join(' | ')} |');
            }
          }
        }
      } else {
        final content = (data['content'] as String?) ?? '';
        if (content.isNotEmpty) {
          buffer.writeln(content);
        }
      }

      final md = buffer.toString();

      final pdf = pw.Document();
      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(24),
          build: (ctx) => [
            pw.Text(
              effectiveTitle,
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

      String safeTitle = effectiveTitle.trim().isEmpty ? 'note' : effectiveTitle.trim();
      safeTitle = safeTitle.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');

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
                    .map((e) => DropdownMenuItem(value: e, child: Text(e)))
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
        subject: 'Partage de note : $effectiveTitle',
        body:
            'Bonjour,\n\nVous trouverez en pièce jointe la note « $effectiveTitle » exportée depuis NotesAgenda (format PDF).\n\n--\nNotesAgenda',
        attachments: [file],
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur d’envoi : $e')),
      );
    }
  }

  // --- duplication d’un item (coller) avec sous-arbre si "page"
  Future<void> _pasteItemFromClipboardHere(BuildContext context) async {
    if (!_NaClipboardItem.hasItem) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Rien à coller. Utilise d’abord “Copier”.')));
      return;
    }
    final db = FirebaseFirestore.instance;

    final srcRef = db
        .collection('${_NaClipboardItem.collection}/${_NaClipboardItem.rubriqueId}/items')
        .doc(_NaClipboardItem.itemId);
    final snap = await srcRef.get();
    if (!snap.exists) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Source introuvable.')));
      return;
    }
    final data = Map<String, dynamic>.from(snap.data() as Map<String, dynamic>);

    final String newTitle = '${_NaClipboardItem.title ?? "Sans titre"} (copie)';
    data['title'] = newTitle;
    data['createdAt'] = FieldValue.serverTimestamp();
    data['archived'] = (data['archived'] ?? false) == true ? true : false;
    data['deleted'] = false;

    final dstCol = db.collection('$parentCollection/$rubriqueId/items');
    final newItemRef = await dstCol.add(data);

    if ((data['type'] as String?) == 'page') {
      final String fromPath =
          '${_NaClipboardItem.collection}/${_NaClipboardItem.rubriqueId}/items/${_NaClipboardItem.itemId}/items';
      final String toPath = '$parentCollection/$rubriqueId/items/${newItemRef.id}/items';
      await _copyItemsRecursively(fromPath, toPath);
    }

    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Élément collé.')));
  }

  Future<void> _copyItemsRecursively(String fromItemsPath, String toItemsPath) async {
    final db = FirebaseFirestore.instance;
    final fromSnap = await db.collection(fromItemsPath).get();

    for (final doc in fromSnap.docs) {
      final data = Map<String, dynamic>.from(doc.data());
      data['createdAt'] = FieldValue.serverTimestamp();
      data['archived'] = (data['archived'] ?? false) == true ? true : false;
      data['deleted'] = false;

      final newItemRef = await db.collection(toItemsPath).add(data);
      if ((data['type'] as String?) == 'page') {
        final childFrom = '$fromItemsPath/${doc.id}/items';
        final childTo = '$toItemsPath/${newItemRef.id}/items';
        await _copyItemsRecursively(childFrom, childTo);
      }
    }
  }

  Future<void> _moveItemTree({
    required String sourceCollection,
    required String sourceRubriqueId,
    required String itemId,
    required String targetCollection,
    required String targetRubriqueId,
    String? targetPageId,
  }) async {
    final db = FirebaseFirestore.instance;

    final srcRef =
        db.collection('$sourceCollection/$sourceRubriqueId/items').doc(itemId);
    final snap = await srcRef.get();
    if (!snap.exists) {
      return;
    }
    final data = Map<String, dynamic>.from(snap.data() as Map<String, dynamic>);
    final type = (data['type'] as String?) ?? 'page';

    data['createdAt'] = FieldValue.serverTimestamp();
    data['archived'] = (data['archived'] ?? false) == true ? true : false;
    data['deleted'] = false;

    String destItemsPath;
    if (targetPageId == null || targetPageId.isEmpty) {
      destItemsPath = '$targetCollection/$targetRubriqueId/items';
    } else {
      destItemsPath =
          '$targetCollection/$targetRubriqueId/items/$targetPageId/items';
    }

    final newItemRef = await db.collection(destItemsPath).add(data);

    if (type == 'page') {
      final fromItemsPath =
          '$sourceCollection/$sourceRubriqueId/items/$itemId/items';
      final toItemsPath = '$destItemsPath/${newItemRef.id}/items';
      await _copyItemsRecursively(fromItemsPath, toItemsPath);
    }

    await srcRef.update({'deleted': true});
  }

  Future<void> _swapItemsOrder(List<QueryDocumentSnapshot> docs, int i, int j) async {
    if (i < 0 || j < 0 || i >= docs.length || j >= docs.length) return;

    final col = FirebaseFirestore.instance.collection('$parentCollection/$rubriqueId/items');
    final docA = docs[i];
    final docB = docs[j];

    final dataA = docA.data() as Map<String, dynamic>;
    final dataB = docB.data() as Map<String, dynamic>;

    final createdA = dataA['createdAt'];
    final createdB = dataB['createdAt'];

    final batch = FirebaseFirestore.instance.batch();
    batch.update(col.doc(docA.id), {'createdAt': createdB ?? FieldValue.serverTimestamp()});
    batch.update(col.doc(docB.id), {'createdAt': createdA ?? FieldValue.serverTimestamp()});
    await batch.commit();
  }
  @override
  Widget build(BuildContext context) {
    final isExplorer = context.watch<LayoutModeProvider>().isExplorer;
    final layoutMode = isExplorer ? RubriqueLayoutMode.explorer : RubriqueLayoutMode.tiles;

    return RequireEntityAuth(
      parentCollection: parentCollection,
      rubriqueId: rubriqueId,
      preAuthenticated: preAuthenticated,
      child: Scaffold(
backgroundColor: isExplorer ? const Color(0xFFF3F3F3) : null,
        appBar: NAAppBar(
          title: rubriqueTitle,
          backgroundColor: baseColor,
          foregroundColor: Colors.white,
        ),
        body: Padding(
          padding: EdgeInsets.all(isExplorer ? 12 : 16),
          child: StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance
                .collection('$parentCollection/$rubriqueId/items')
                .where('deleted', isEqualTo: false)
                .where('archived', isEqualTo: false)
                .orderBy('createdAt', descending: true)
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(child: Text('Erreur : ${snapshot.error}'));
              }
              final docs = snapshot.data?.docs ?? [];
              if (docs.isEmpty) {
                return const Center(child: Text('Aucun élément', style: TextStyle(fontSize: 18)));
              }

              final pageDocs = <QueryDocumentSnapshot>[];
              final inlineDocs = <QueryDocumentSnapshot>[];
              for (final d in docs) {
                final data = d.data() as Map<String, dynamic>;
                if ((data['type'] as String?) == 'inline') {
                  inlineDocs.add(d);
                } else {
                  pageDocs.add(d);
                }
              }

              return SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (pageDocs.isNotEmpty)
                      if (layoutMode == RubriqueLayoutMode.explorer)
                        ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: pageDocs.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final doc = pageDocs[index];
                            final data = doc.data() as Map<String, dynamic>;
                            final title = (data['title'] as String?) ?? 'Sans titre';
                            final content = (data['content'] as String?) ?? '';
                            final type = (data['type'] as String?) ?? 'page';
                            final icon = _iconForItem(data);

                            return _ItemExplorerTile(
                              title: title,
                              subtitle: _subtitleForType(type, content),
                              icon: icon,
                              accentColor: baseColor,
                              onTap: () async {
                                  final ok = await SecurityService.instance.ensureUnlocked(
                                      context, 'ent:$parentCollection/$rubriqueId/${doc.id}');
                                  if (!ok) return;

                                  if (type == 'pdca') {
                                    await Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => PdcaScreen(
                                          docRef:
                                              doc.reference as DocumentReference<Map<String, dynamic>>,
                                          baseColor: baseColor,
                                        ),
                                      ),
                                    );
                                  } else if (type == 'table') {
                                    await Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => TableSheetScreen(
                                          docRef:
                                              doc.reference as DocumentReference<Map<String, dynamic>>,
                                          baseColor: baseColor,
                                        ),
                                      ),
                                    );
                                  } else if (type == 'grid') {
                                    await Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => GridNotepadScreen(
                                          docRef:
                                              doc.reference as DocumentReference<Map<String, dynamic>>,
                                          baseColor: baseColor,
                                        ),
                                      ),
                                    );
                                  } else if (type == 'planning') {
                                    await Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => PlanningScreen(
                                          docRef:
                                              doc.reference as DocumentReference<Map<String, dynamic>>,
                                          baseColor: baseColor,
                                        ),
                                      ),
                                    );
                                  } else if (type == 'conges') {
                                    await Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => CongesScreen(
                                          docRef:
                                              doc.reference as DocumentReference<Map<String, dynamic>>,
                                          baseColor: baseColor,
                                        ),
                                      ),
                                    );
                                  } else if (type == 'demande_conges') {
                                    await Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => DemandeCongesScreen(
                                          docRef:
                                              doc.reference as DocumentReference<Map<String, dynamic>>,
                                          baseColor: baseColor,
                                        ),
                                      ),
                                    );
                                  } else if (type == 'polycompetence') {
                                    await Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => rh.PolyCompetenceScreen(
                                          docRef:
                                              doc.reference as DocumentReference<Map<String, dynamic>>,
                                          color: baseColor,
                                        ),
                                      ),
                                    );
                                  } else if (type == 'page') {
                                    await Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => RubriqueItemsListPage(
                                          parentCollection: '$parentCollection/$rubriqueId/items',
                                          rubriqueId: doc.id,
                                          rubriqueTitle: title,
                                          baseColor: baseColor,
                                          preAuthenticated: true,
                                        ),
                                      ),
                                    );
                                  } else {
                                    await Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => NoteReadScreen(
                                          title: title,
                                          content: content,
                                          baseColor: baseColor,
                                          onEdit: (newTitle, newContent) async {
                                            await FirestoreService().updateItemInRubrique(
                                              parentCollection: parentCollection,
                                              rubriqueId: rubriqueId,
                                              itemId: doc.id,
                                              newTitle: newTitle,
                                              newContent: newContent,
                                            );
                                          },
                                        ),
                                      ),
                                    );
                                  }
                              },
                              onMenuSelected: (value) async {
                                  final service = FirestoreService();
                                  if (value == 'edit') {
                                    await Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => NoteEditScreen(
                                          initialTitle: title,
                                          initialContent: content,
                                          baseColor: baseColor,
                                          onSave: (newTitle, newContent) async {
                                            await service.updateItemInRubrique(
                                              parentCollection: parentCollection,
                                              rubriqueId: rubriqueId,
                                              itemId: doc.id,
                                              newTitle: newTitle,
                                              newContent: newContent,
                                            );
                                          },
                                        ),
                                      ),
                                    );
                                  } else if (value == 'up') {
                                    if (index >= pageDocs.length - 1) {
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(content: Text('Déjà en haut.')),
                                      );
                                      return;
                                    }
                                    await _swapItemsOrder(pageDocs, index, index + 1);
                                  } else if (value == 'down') {
                                    if (index <= 0) {
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(content: Text('Déjà en bas.')),
                                      );
                                      return;
                                    }
                                    await _swapItemsOrder(pageDocs, index, index - 1);
                                  } else if (value == 'move') {
                                    final dest = await _askMoveDestination(context);
                                    if (dest == null) return;

                                    if (dest['rubriqueId'] == null ||
                                        dest['rubriqueId']!.isEmpty) {
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                            content: Text('Choisis un dossier de destination.')),
                                      );
                                      return;
                                    }

                                    await _moveItemTree(
                                      sourceCollection: parentCollection,
                                      sourceRubriqueId: rubriqueId,
                                      itemId: doc.id,
                                      targetCollection: dest['collection']!,
                                      targetRubriqueId: dest['rubriqueId']!,
                                      targetPageId: dest['pageId'],
                                    );

                                    if (!context.mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('Élément déplacé.')),
                                    );
                                  } else if (value == 'copy') {
                                    _NaClipboardItem.setItem(
                                      col: parentCollection,
                                      rub: rubriqueId,
                                      id: doc.id,
                                      itemTitle: title,
                                      itemType: type,
                                    );
                                    if (!context.mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                          content: Text(
                                              'Élément copié : "$title". Ouvre une rubrique et choisis Coller.')),
                                    );
                                  } else if (value == 'paste') {
                                    await _pasteItemFromClipboardHere(context);
                                  } else if (value == 'protect') {
                                    final mode =
                                        await _pickModeDialog(context, allowInherit: true);
                                    if (mode != null) {
                                      await service.setItemLockMode(
                                        collection: parentCollection,
                                        rubriqueId: rubriqueId,
                                        itemId: doc.id,
                                        mode: mode,
                                      );
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(
                                              content: Text('Protection mise à jour.')),
                                        );
                                      }
                                    }
                                  } else if (value == 'send_mail') {
                                    await _sendItemByEmail(
                                      context: context,
                                      title: title,
                                      type: type,
                                      data: data,
                                    );
                                  } else if (value == 'archive') {
                                    await service.archiveItemInRubrique(
                                      parentCollection: parentCollection,
                                      rubriqueId: rubriqueId,
                                      itemId: doc.id,
                                    );
                                  } else if (value == 'delete') {
                                    final ok = await showDialog<bool>(
                                          context: context,
                                          builder: (_) => AlertDialog(
                                            title: const Text('Supprimer ?'),
                                            content: const Text(
                                                'L\'élément sera déplacé dans la Corbeille.'),
                                            actions: [
                                              TextButton(
                                                  onPressed: () =>
                                                      Navigator.pop(context, false),
                                                  child: const Text('Annuler')),
                                              FilledButton(
                                                  onPressed: () =>
                                                      Navigator.pop(context, true),
                                                  child: const Text('Supprimer')),
                                            ],
                                          ),
                                        ) ??
                                        false;
                                    if (!ok) return;
                                    await service.softDeleteItemInRubrique(
                                      parentCollection: parentCollection,
                                      rubriqueId: rubriqueId,
                                      itemId: doc.id,
                                    );
                                    if (!context.mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                          content: Text('Élément envoyé dans la Corbeille.')),
                                    );
                                  }
                              },
                            );
                          },
                        )
                      else
                        LayoutBuilder(
                          builder: (context, constraints) {
                            const minTile = 140.0;
                            final crossAxisCount =
                                (constraints.maxWidth / minTile).floor().clamp(2, 6);
                            return GridView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: crossAxisCount,
                                mainAxisSpacing: 16,
                                crossAxisSpacing: 16,
                                childAspectRatio: 1,
                              ),
                              itemCount: pageDocs.length,
                              itemBuilder: (context, index) {
                                final doc = pageDocs[index];
                                final data = doc.data() as Map<String, dynamic>;
                                final title = (data['title'] as String?) ?? 'Sans titre';
                                final content = (data['content'] as String?) ?? '';
                                final type = (data['type'] as String?) ?? 'page';
                                final icon = _iconForItem(data);
                                return _ItemSquareTile(
                                  title: title,
                                  icon: icon,
                                  color: baseColor,
                                  onTap: () async {
                                    final ok = await SecurityService.instance.ensureUnlocked(
                                        context, 'ent:$parentCollection/$rubriqueId/${doc.id}');
                                    if (!ok) return;

                                    if (type == 'pdca') {
                                      await Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => PdcaScreen(
                                            docRef: doc.reference
                                                as DocumentReference<Map<String, dynamic>>,
                                            baseColor: baseColor,
                                          ),
                                        ),
                                      );
                                    } else if (type == 'table') {
                                      await Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => TableSheetScreen(
                                            docRef: doc.reference
                                                as DocumentReference<Map<String, dynamic>>,
                                            baseColor: baseColor,
                                          ),
                                        ),
                                      );
                                    } else if (type == 'grid') {
                                      await Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => GridNotepadScreen(
                                            docRef: doc.reference
                                                as DocumentReference<Map<String, dynamic>>,
                                            baseColor: baseColor,
                                          ),
                                        ),
                                      );
                                    } else if (type == 'planning') {
                                      await Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => PlanningScreen(
                                            docRef: doc.reference
                                                as DocumentReference<Map<String, dynamic>>,
                                            baseColor: baseColor,
                                          ),
                                        ),
                                      );
                                    } else if (type == 'conges') {
                                      await Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => CongesScreen(
                                            docRef: doc.reference
                                                as DocumentReference<Map<String, dynamic>>,
                                            baseColor: baseColor,
                                          ),
                                        ),
                                      );
                                    } else if (type == 'demande_conges') {
                                      await Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => DemandeCongesScreen(
                                            docRef: doc.reference
                                                as DocumentReference<Map<String, dynamic>>,
                                            baseColor: baseColor,
                                          ),
                                        ),
                                      );
                                    } else if (type == 'polycompetence') {
                                      await Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => rh.PolyCompetenceScreen(
                                            docRef: doc.reference
                                                as DocumentReference<Map<String, dynamic>>,
                                            color: baseColor,
                                          ),
                                        ),
                                      );
                                    } else if (type == 'page') {
                                      await Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => RubriqueItemsListPage(
                                            parentCollection:
                                                '$parentCollection/$rubriqueId/items',
                                            rubriqueId: doc.id,
                                            rubriqueTitle: title,
                                            baseColor: baseColor,
                                            preAuthenticated: true,
                                          ),
                                        ),
                                      );
                                    } else {
                                      await Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => NoteReadScreen(
                                            title: title,
                                            content: content,
                                            baseColor: baseColor,
                                            onEdit: (newTitle, newContent) async {
                                              await FirestoreService().updateItemInRubrique(
                                                parentCollection: parentCollection,
                                                rubriqueId: rubriqueId,
                                                itemId: doc.id,
                                                newTitle: newTitle,
                                                newContent: newContent,
                                              );
                                            },
                                          ),
                                        ),
                                      );
                                    }
                                  },
                                  onMenuSelected: (value) async {
                                    final service = FirestoreService();
                                    if (value == 'edit') {
                                      await Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => NoteEditScreen(
                                            initialTitle: title,
                                            initialContent: content,
                                            baseColor: baseColor,
                                            onSave: (newTitle, newContent) async {
                                              await service.updateItemInRubrique(
                                                parentCollection: parentCollection,
                                                rubriqueId: rubriqueId,
                                                itemId: doc.id,
                                                newTitle: newTitle,
                                                newContent: newContent,
                                              );
                                            },
                                          ),
                                        ),
                                      );
                                    } else if (value == 'up') {
                                      if (index >= pageDocs.length - 1) {
                                        if (!context.mounted) return;
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(content: Text('Déjà en haut.')),
                                        );
                                        return;
                                      }
                                      await _swapItemsOrder(pageDocs, index, index + 1);
                                    } else if (value == 'down') {
                                      if (index <= 0) {
                                        if (!context.mounted) return;
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(content: Text('Déjà en bas.')),
                                        );
                                        return;
                                      }
                                      await _swapItemsOrder(pageDocs, index, index - 1);
                                    } else if (value == 'move') {
                                      final dest = await _askMoveDestination(context);
                                      if (dest == null) return;

                                      if (dest['rubriqueId'] == null || dest['rubriqueId']!.isEmpty) {
                                        if (!context.mounted) return;
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(content: Text('Choisis un dossier de destination.')),
                                        );
                                        return;
                                      }

                                      await _moveItemTree(
                                        sourceCollection: parentCollection,
                                        sourceRubriqueId: rubriqueId,
                                        itemId: doc.id,
                                        targetCollection: dest['collection']!,
                                        targetRubriqueId: dest['rubriqueId']!,
                                        targetPageId: dest['pageId'],
                                      );

                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(content: Text('Élément déplacé.')),
                                      );
                                    } else if (value == 'copy') {
                                      _NaClipboardItem.setItem(
                                        col: parentCollection,
                                        rub: rubriqueId,
                                        id: doc.id,
                                        itemTitle: title,
                                        itemType: type,
                                      );
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                            content: Text(
                                                'Élément copié : "$title". Ouvre une rubrique et choisis Coller.')),
                                      );
                                    } else if (value == 'paste') {
                                      await _pasteItemFromClipboardHere(context);
                                    } else if (value == 'protect') {
                                      final mode =
                                          await _pickModeDialog(context, allowInherit: true);
                                      if (mode != null) {
                                        await service.setItemLockMode(
                                          collection: parentCollection,
                                          rubriqueId: rubriqueId,
                                          itemId: doc.id,
                                          mode: mode,
                                        );
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            const SnackBar(content: Text('Protection mise à jour.')),
                                          );
                                        }
                                      }
                                    } else if (value == 'send_mail') {
                                      await _sendItemByEmail(
                                        context: context,
                                        title: title,
                                        type: type,
                                        data: data,
                                      );
                                    } else if (value == 'archive') {
                                      await service.archiveItemInRubrique(
                                        parentCollection: parentCollection,
                                        rubriqueId: rubriqueId,
                                        itemId: doc.id,
                                      );
                                    } else if (value == 'delete') {
                                      final ok = await showDialog<bool>(
                                            context: context,
                                            builder: (_) => AlertDialog(
                                              title: const Text('Supprimer ?'),
                                              content: const Text(
                                                  'L\'élément sera déplacé dans la Corbeille.'),
                                              actions: [
                                                TextButton(
                                                    onPressed: () => Navigator.pop(context, false),
                                                    child: const Text('Annuler')),
                                                FilledButton(
                                                    onPressed: () => Navigator.pop(context, true),
                                                    child: const Text('Supprimer')),
                                              ],
                                            ),
                                          ) ??
                                          false;
                                      if (!ok) return;
                                      await service.softDeleteItemInRubrique(
                                        parentCollection: parentCollection,
                                        rubriqueId: rubriqueId,
                                        itemId: doc.id,
                                      );
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                            content: Text('Élément envoyé dans la Corbeille.')),
                                      );
                                    }
                                  },
                                );
                              },
                            );
                          },
                        ),
                    if (inlineDocs.isNotEmpty) const SizedBox(height: 16),
                    ...inlineDocs.map((doc) {
                      final data = doc.data() as Map<String, dynamic>;
                      final content = (data['content'] as String?) ?? '';
                      if (layoutMode == RubriqueLayoutMode.explorer) {
                        return _InlineExplorerBlock(
                          content: content,
                          accentColor: baseColor,
                          onTap: () async {
                            final ok = await SecurityService.instance.ensureUnlocked(
                                context, 'ent:$parentCollection/$rubriqueId/${doc.id}');
                            if (!ok) return;

                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => FullScreenTextEditor(
                                  docRef: doc.reference,
                                  baseColor: baseColor,
                                  onArchive: () async {
                                    await FirestoreService().archiveItemInRubrique(
                                      parentCollection: parentCollection,
                                      rubriqueId: rubriqueId,
                                      itemId: doc.id,
                                    );
                                  },
                                  onDelete: () async {
                                    await FirestoreService().softDeleteItemInRubrique(
                                      parentCollection: parentCollection,
                                      rubriqueId: rubriqueId,
                                      itemId: doc.id,
                                    );
                                  },
                                  onConvertToFolder: () async {
                                    await doc.reference
                                        .update({'type': 'page', 'title': 'Sans titre'});
                                  },
                                ),
                              ),
                            );
                          },
                          onMenuSelected: (value) async {
                            final service = FirestoreService();
                            if (value == 'convert') {
                              await doc.reference
                                  .update({'type': 'page', 'title': 'Sans titre'});
                            } else if (value == 'move') {
                              final dest = await _askMoveDestination(context);
                              if (dest == null) return;

                              if (dest['rubriqueId'] == null || dest['rubriqueId']!.isEmpty) {
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                      content: Text('Choisis un dossier de destination.')),
                                );
                                return;
                              }

                              await _moveItemTree(
                                sourceCollection: parentCollection,
                                sourceRubriqueId: rubriqueId,
                                itemId: doc.id,
                                targetCollection: dest['collection']!,
                                targetRubriqueId: dest['rubriqueId']!,
                                targetPageId: dest['pageId'],
                              );

                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Élément déplacé.')),
                              );
                            } else if (value == 'protect') {
                              final mode =
                                  await _pickModeDialog(context, allowInherit: true);
                              if (mode != null) {
                                await service.setItemLockMode(
                                  collection: parentCollection,
                                  rubriqueId: rubriqueId,
                                  itemId: doc.id,
                                  mode: mode,
                                );
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Protection mise à jour.')),
                                  );
                                }
                              }
                            } else if (value == 'send_mail') {
                              final t = (data['title'] as String?) ?? 'Sans titre';
                              await _sendItemByEmail(
                                context: context,
                                title: t,
                                type: (data['type'] as String?) ?? 'inline',
                                data: data,
                              );
                            } else if (value == 'archive') {
                              await service.archiveItemInRubrique(
                                parentCollection: parentCollection,
                                rubriqueId: rubriqueId,
                                itemId: doc.id,
                              );
                            } else if (value == 'delete') {
                              await service.softDeleteItemInRubrique(
                                parentCollection: parentCollection,
                                rubriqueId: rubriqueId,
                                itemId: doc.id,
                              );
                            }
                          },
                        );
                      }

                      return _InlineFullWidthBlock(
                        content: content,
                        color: baseColor,
                        onTap: () async {
                          final ok = await SecurityService.instance.ensureUnlocked(
                              context, 'ent:$parentCollection/$rubriqueId/${doc.id}');
                          if (!ok) return;

                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => FullScreenTextEditor(
                                docRef: doc.reference,
                                baseColor: baseColor,
                                onArchive: () async {
                                  await FirestoreService().archiveItemInRubrique(
                                    parentCollection: parentCollection,
                                    rubriqueId: rubriqueId,
                                    itemId: doc.id,
                                  );
                                },
                                onDelete: () async {
                                  await FirestoreService().softDeleteItemInRubrique(
                                    parentCollection: parentCollection,
                                    rubriqueId: rubriqueId,
                                    itemId: doc.id,
                                  );
                                },
                                onConvertToFolder: () async {
                                  await doc.reference
                                      .update({'type': 'page', 'title': 'Sans titre'});
                                },
                              ),
                            ),
                          );
                        },
                        onMenuSelected: (value) async {
                          final service = FirestoreService();
                          if (value == 'convert') {
                            await doc.reference
                                .update({'type': 'page', 'title': 'Sans titre'});
                          } else if (value == 'move') {
                            final dest = await _askMoveDestination(context);
                            if (dest == null) return;

                            if (dest['rubriqueId'] == null ||
                                dest['rubriqueId']!.isEmpty) {
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text('Choisis un dossier de destination.')),
                              );
                              return;
                            }

                            await _moveItemTree(
                              sourceCollection: parentCollection,
                              sourceRubriqueId: rubriqueId,
                              itemId: doc.id,
                              targetCollection: dest['collection']!,
                              targetRubriqueId: dest['rubriqueId']!,
                              targetPageId: dest['pageId'],
                            );

                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Élément déplacé.')),
                            );
                          } else if (value == 'protect') {
                            final mode =
                                await _pickModeDialog(context, allowInherit: true);
                            if (mode != null) {
                              await service.setItemLockMode(
                                collection: parentCollection,
                                rubriqueId: rubriqueId,
                                itemId: doc.id,
                                mode: mode,
                              );
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                      content: Text('Protection mise à jour.')),
                                );
                              }
                            }
                          } else if (value == 'send_mail') {
                            final t = (data['title'] as String?) ?? 'Sans titre';
                            await _sendItemByEmail(
                              context: context,
                              title: t,
                              type: (data['type'] as String?) ?? 'inline',
                              data: data,
                            );
                          } else if (value == 'archive') {
                            await service.archiveItemInRubrique(
                              parentCollection: parentCollection,
                              rubriqueId: rubriqueId,
                              itemId: doc.id,
                            );
                          } else if (value == 'delete') {
                            await service.softDeleteItemInRubrique(
                              parentCollection: parentCollection,
                              rubriqueId: rubriqueId,
                              itemId: doc.id,
                            );
                          }
                        },
                      );
                    }),
                  ],
                ),
              );
            },
          ),
        ),
        floatingActionButton: FloatingActionButton(
          backgroundColor: baseColor,
          onPressed: () => _showAddMenu(context),
          child: const Icon(Icons.add, color: Colors.white),
        ),
      ),
    );
  }

  String _subtitleForType(String type, String content) {
    switch (type) {
      case 'page':
        return 'Dossier';
      case 'pdca':
        return 'PDCA';
      case 'table':
        return 'Tableau';
      case 'grid':
        return 'Quadrillage';
      case 'planning':
        return 'Planning';
      case 'conges':
        return 'Congés';
      case 'demande_conges':
        return 'Demande de congés';
      case 'polycompetence':
        return 'Grille de polycompétence';
      case 'inline':
        return 'Texte libre';
      default:
        final line = content.split('\n').map((e) => e.trim()).firstWhere(
              (e) => e.isNotEmpty,
              orElse: () => '',
            );
        return line;
    }
  }


  Future<Map<String, String?>?> _askMoveDestination(BuildContext context) async {
    String? selectedCollection; // '1'..'10'
    String? selectedRubriqueId; // dossier top-level
    String? selectedPageId; // sous-dossier (item 'page')
    List<Map<String, String>> rubriques = [];
    List<Map<String, String>> pages = [];

    final topPages = await _loadFixedTopLevelPagesUsingLabelsExact();
    if (topPages.isEmpty) {
      if (!context.mounted) return null;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Aucune page 1–10 trouvée.')));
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
                      labelText: 'Page (1–10)', border: OutlineInputBorder()),
                  value: selectedCollection,
                  items: topPages
                      .map((p) => DropdownMenuItem(
                          value: p['id'], child: Text(p['label'] ?? p['id']!)))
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
                      labelText: 'Dossier (rubrique)', border: OutlineInputBorder()),
                  value: selectedRubriqueId,
                  items: rubriques
                      .map((r) => DropdownMenuItem(
                            value: r['id'],
                            child: Text(r['title']!),
                          ))
                      .toList(),
                  onChanged: (v) async {
                    setSB(() {
                      selectedRubriqueId = v;
                      selectedPageId = null;
                      pages = [];
                    });
                    if (v != null) {
                      pages = await _loadSubfolders(selectedCollection!, v);
                      setSB(() {});
                    }
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  isExpanded: true,
                  decoration: const InputDecoration(
                      labelText: 'Sous-dossier (page) — optionnel',
                      border: OutlineInputBorder()),
                  value: selectedPageId,
                  items: [
                    const DropdownMenuItem(value: null, child: Text('— Aucun —')),
                    ...pages.map(
                        (p) => DropdownMenuItem(value: p['id'], child: Text(p['title']!))),
                  ],
                  onChanged: (v) => setSB(() => selectedPageId = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, null), child: const Text('Annuler')),
            FilledButton(
              onPressed: (selectedCollection == null)
                  ? null
                  : () => Navigator.pop<Map<String, String?>>(context, {
                        'collection': selectedCollection,
                        'rubriqueId': selectedRubriqueId,
                        'pageId': selectedPageId,
                      }),
              child: const Text('Déplacer'),
            ),
          ],
        ),
      ),
    );
  }

  Future<List<Map<String, String>>> _loadFixedTopLevelPagesUsingLabelsExact() async {
    final List<Map<String, String>> result = [];
    final col = FirebaseFirestore.instance.collection('labels');
    for (int i = 1; i <= 10; i++) {
      final id = i.toString();
      final doc = await col.doc(id).get();
      String label = 'Page $i';
      if (doc.exists) {
        final data = doc.data();
        if (data != null) {
          final l1 = (data['label'] ?? '').toString().trim();
          final l2 = (data['title'] ?? '').toString().trim();
          final l3 = (data['name'] ?? '').toString().trim();
          final firstNonEmpty =
              [l1, l2, l3].firstWhere((s) => s.isNotEmpty, orElse: () => '');
          if (firstNonEmpty.isNotEmpty) label = firstNonEmpty;
        }
      }
      result.add({'id': id, 'label': label});
    }
    return result;
  }

  Future<List<Map<String, String>>> _loadRubriques(String collectionName) async {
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
      String collection, String rubriqueId) async {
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
      return {'id': d.id, 'title': (m['title'] as String?) ?? 'Sans titre'};
    }).toList();
  }
}

class _ItemSquareTile extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final void Function(String value) onMenuSelected;

  const _ItemSquareTile({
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
                    child: Icon(icon, size: isSmallScreen ? 34 : 40, color: Colors.white),
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12.0),
                    child: Text(
                      displayTitle,
                      textAlign: TextAlign.center,
                      maxLines: isSmallScreen ? 3 : 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: isSmallScreen ? 16 : 18,
                        height: 1.2,
                        shadows: const [
                          Shadow(color: Colors.black26, blurRadius: 2, offset: Offset(0, 1)),
                        ],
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

/// Style "Windows explorateur" : une ligne neutre + une couleur d'accent.
class _ItemExplorerTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color accentColor;
  final VoidCallback onTap;
  final void Function(String value) onMenuSelected;

  const _ItemExplorerTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
    required this.onTap,
    required this.onMenuSelected,
  });

  @override
  Widget build(BuildContext context) {
    final bg = Theme.of(context).cardColor;
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.black12),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: accentColor.withOpacity(0.16),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: accentColor.withOpacity(0.22)),
                ),
                child: Icon(icon, color: accentColor, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: Theme.of(context).textTheme.bodySmall?.color?.withOpacity(0.7),
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Actions',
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

/// Variante explorer pour le "texte libre".
class _InlineExplorerBlock extends StatelessWidget {
  final String content;
  final Color accentColor;
  final VoidCallback onTap;
  final void Function(String value) onMenuSelected;

  const _InlineExplorerBlock({
    required this.content,
    required this.accentColor,
    required this.onTap,
    required this.onMenuSelected,
  });

  @override
  Widget build(BuildContext context) {
    final lines = content
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList(growable: false);
    final title = lines.isNotEmpty ? lines.first : 'Texte libre';
    final subtitle = lines.length > 1 ? lines.skip(1).join(' • ') : '—';

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.black12),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: accentColor.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: accentColor.withOpacity(0.20)),
                  ),
                  child: Icon(Icons.notes_rounded, color: accentColor, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context).textTheme.bodySmall?.color?.withOpacity(0.7),
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Actions',
                  onSelected: onMenuSelected,
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'convert', child: Text('Convertir en dossier')),
                    PopupMenuItem(value: 'move', child: Text('Déplacer')),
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
      ),
    );
  }
}

class _InlineFullWidthBlock extends StatelessWidget {
  final String content;
  final Color color;
  final VoidCallback onTap;
  final void Function(String value) onMenuSelected;

  const _InlineFullWidthBlock({
    required this.content,
    required this.color,
    required this.onTap,
    required this.onMenuSelected,
  });

  @override
  Widget build(BuildContext context) {
    final gradient = LinearGradient(
      colors: [color.withOpacity(0.85), color.withOpacity(0.55)],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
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
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Stack(
          children: [
            Positioned(
              right: 4,
              top: 4,
              child: PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert, color: Colors.white),
                onSelected: onMenuSelected,
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'convert', child: Text('Convertir en dossier')),
                  PopupMenuItem(value: 'move', child: Text('Déplacer')),
                  PopupMenuItem(value: 'protect', child: Text('Protéger…')),
                  PopupMenuItem(value: 'send_mail', child: Text('Envoyer par mail')),
                  PopupMenuItem(value: 'archive', child: Text('Archiver')),
                  PopupMenuItem(value: 'delete', child: Text('Mettre à la corbeille')),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 18),
              child: Text(
                (content.isEmpty) ? '—' : content,
                style: const TextStyle(
                  fontSize: 20,
                  height: 1.45,
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class FullScreenTextEditor extends StatefulWidget {
  final DocumentReference docRef;
  final Color baseColor;
  final bool preAuthenticated;
  final Future<void> Function() onArchive;
  final Future<void> Function() onDelete;
  final Future<void> Function() onConvertToFolder;

  const FullScreenTextEditor({
    super.key,
    required this.docRef,
    required this.baseColor,
    required this.onArchive,
    required this.onDelete,
    required this.onConvertToFolder,
    this.preAuthenticated = false,
  });

  @override
  State<FullScreenTextEditor> createState() => _FullScreenTextEditorState();
}

class _FullScreenTextEditorState extends State<FullScreenTextEditor> {
  final _controller = TextEditingController();
  bool _saving = false;
  bool _loading = true;
  String? _error;
  String _title = 'Texte libre';

  @override
  void initState() {
    super.initState();
    _loadContent();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadContent() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final snap = await widget.docRef.get();
      final data = snap.data() as Map<String, dynamic>?;

      final rawContent = data?['content'];
      final rawTitle = data?['title'];

      _controller.text = (rawContent is String)
          ? rawContent
          : (rawContent?.toString() ?? '');

      final resolvedTitle = (rawTitle is String) ? rawTitle : (rawTitle?.toString() ?? '');
      _title = resolvedTitle.trim().isEmpty ? 'Texte libre' : resolvedTitle.trim();
    } catch (e) {
      _error = "Impossible d'ouvrir ce texte libre.\n\nDétail : $e";
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _saveContent() async {
    if (_saving) return;
    setState(() => _saving = true);

    try {
      await widget.docRef.update({
        'content': _controller.text.trim(),
        'title': _title,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Erreur d'enregistrement : $e")),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showMenu() {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.save_outlined),
              title: const Text('Enregistrer'),
              onTap: () {
                Navigator.pop(context);
                _saveContent();
              },
            ),
            ListTile(
              leading: const Icon(Icons.folder_open),
              title: const Text('Convertir en dossier'),
              onTap: () {
                Navigator.pop(context);
                widget.onConvertToFolder();
                Navigator.pop(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.archive_outlined),
              title: const Text('Archiver'),
              onTap: () {
                Navigator.pop(context);
                widget.onArchive();
                Navigator.pop(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Mettre à la corbeille'),
              onTap: () {
                Navigator.pop(context);
                widget.onDelete();
                Navigator.pop(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isExplorer = context.watch<LayoutModeProvider>().isExplorer;

    final bg = isExplorer
        ? Theme.of(context).scaffoldBackgroundColor
        : widget.baseColor.withOpacity(0.1);

    final editorCard = Container(
      decoration: BoxDecoration(
        color: isExplorer ? Colors.white : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        border: isExplorer ? Border.all(color: Colors.black12) : null,
      ),
      padding: const EdgeInsets.all(12),
      child: TextField(
        controller: _controller,
        maxLines: null,
        keyboardType: TextInputType.multiline,
        decoration: const InputDecoration(
          border: InputBorder.none,
          hintText: 'Écris ton texte ici...',
        ),
        style: const TextStyle(fontSize: 18, height: 1.5),
        onChanged: (_) => _saveContent(),
      ),
    );

    return Scaffold(
      backgroundColor: bg,
      appBar: NAAppBar(
        title: _title,
        backgroundColor: widget.baseColor,
        actions: [
          IconButton(
            tooltip: 'Menu',
            icon: const Icon(Icons.more_vert),
            onPressed: _showMenu,
          ),
        ],
      ),
      body: Stack(
        children: [
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_error != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 16),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _loadContent,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Réessayer'),
                    ),
                  ],
                ),
              ),
            )
          else
            SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: editorCard,
            ),
          if (_saving)
            const Positioned(
              bottom: 12,
              right: 12,
              child: CircularProgressIndicator(),
            ),
        ],
      ),
    );
  }
}
