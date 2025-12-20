// lib/screens/hse/near_miss_form_screen.dart
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../services/email_service.dart';
import '../../services/firestore_service.dart';
import '../note_edit_screen.dart';

/// Formulaire HSE — Presqu-accident
class NearMissFormScreen extends StatefulWidget {
  const NearMissFormScreen({
    Key? key,
    this.collectionName,
    this.baseColor,
    this.rubriqueTitle,
  }) : super(key: key);

  static const routeName = '/hse/near_miss';

  final String? collectionName; // ex: '1'..'10'
  final Color? baseColor;
  final String? rubriqueTitle;

  @override
  State<NearMissFormScreen> createState() => _NearMissFormScreenState();
}

class _NearMissFormScreenState extends State<NearMissFormScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  // Identité
  final TextEditingController _nomCtrl = TextEditingController();
  final TextEditingController _prenomCtrl = TextEditingController();
  final TextEditingController _serviceCtrl = TextEditingController();
  DateTime _date = DateTime.now();

  String? _employeeId;

  // Lieu du précurseur
  List<String> _placeLabels =
      List<String>.generate(8, (int i) => 'Place ${i + 1}');
  int? _selectedPlace;

  // Contenus principaux
  final TextEditingController _precurseurSignaleCtrl =
      TextEditingController();
  final TextEditingController _actionsPreventionCtrl =
      TextEditingController();

  // Petits cadres
  String _pdcaStep = 'Plan';
  String _hseCategory = 'Sécurité';

  String get _effectiveRubriqueTitle =>
      widget.rubriqueTitle ?? "Formulaire presqu'accidents";

  @override
  void dispose() {
    _nomCtrl.dispose();
    _prenomCtrl.dispose();
    _serviceCtrl.dispose();
    _precurseurSignaleCtrl.dispose();
    _actionsPreventionCtrl.dispose();
    super.dispose();
  }

  Map<String, dynamic>? _routeArgs(BuildContext context) {
    final Object? args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map<String, dynamic>) return args;
    return null;
  }

  // ---------- Sélection salarié ----------

  Future<void> _pickEmployee() async {
    try {
      final snap = await FirebaseFirestore.instance
          .collection('employees')
          .where('active', isEqualTo: true)
          .orderBy('lastName')
          .orderBy('firstName')
          .get();

      final docs = snap.docs;

      if (docs.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Aucun salarié trouvé. Ajoute-les dans "Gestion des salariés" (engrenage).',
            ),
          ),
        );
        return;
      }

      final String? selectedId = await showDialog<String>(
        context: context,
        builder: (BuildContext dialogCtx) {
          return AlertDialog(
            title: const Text('Choisir un salarié'),
            content: SizedBox(
              width: double.maxFinite,
              height: 360,
              child: ListView.builder(
                itemCount: docs.length,
                itemBuilder: (BuildContext context, int index) {
                  final data = docs[index].data();
                  final String fullName =
                      (data['fullName'] as String?) ?? '';
                  final String service =
                      (data['service'] as String?) ?? '';
                  if (fullName.isEmpty) {
                    return const SizedBox.shrink();
                  }
                  return ListTile(
                    title: Text(fullName),
                    subtitle:
                        service.isNotEmpty ? Text(service) : null,
                    onTap: () =>
                        Navigator.pop(dialogCtx, docs[index].id),
                  );
                },
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx),
                child: const Text('Annuler'),
              ),
            ],
          );
        },
      );

      if (selectedId == null) return;

      final employee =
          docs.firstWhere((d) => d.id == selectedId).data();

      String lastName = (employee['lastName'] as String?) ?? '';
      String firstName = (employee['firstName'] as String?) ?? '';
      final String service = (employee['service'] as String?) ?? '';
      final String fullName = (employee['fullName'] as String?) ?? '';

      if (lastName.isEmpty || firstName.isEmpty) {
        final List<String> parts = fullName
            .split(' ')
            .where((String p) => p.trim().isNotEmpty)
            .toList();
        if (parts.length >= 2) {
          firstName = parts.take(parts.length - 1).join(' ');
          lastName = parts.last;
        } else {
          lastName = fullName;
        }
      }

      setState(() {
        _employeeId = selectedId;
        _nomCtrl.text = lastName;
        _prenomCtrl.text = firstName;
        _serviceCtrl.text = service;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur chargement salariés : $e')),
      );
    }
  }

  // ---------- Markdown pour l’éditeur générique ----------

  String _toMarkdown() {
    final StringBuffer b = StringBuffer();
    b.writeln('# Formulaire presqu-accident');
    b.writeln();
    b.writeln('**Nom**: ${_nomCtrl.text.trim()}  ');
    b.writeln('**Prénom**: ${_prenomCtrl.text.trim()}  ');
    b.writeln('**Service**: ${_serviceCtrl.text.trim()}  ');
    b.writeln(
      '**Date**: ${MaterialLocalizations.of(context).formatMediumDate(_date)}',
    );
    b.writeln();
    b.writeln('## Lieu du précurseur');
    b.writeln(
      '- Sélection: ${_selectedPlace == null ? '-' : _placeLabels[_selectedPlace!]}',
    );
    b.writeln();
    b.writeln('## Précurseur signalé');
    b.writeln(_precurseurSignaleCtrl.text.trim().isEmpty
        ? '-'
        : _precurseurSignaleCtrl.text.trim());
    b.writeln();
    b.writeln('## Proposition d’actions de prévention');
    b.writeln(_actionsPreventionCtrl.text.trim().isEmpty
        ? '-'
        : _actionsPreventionCtrl.text.trim());
    b.writeln();
    b.writeln('**PDCA**: $_pdcaStep  ');
    b.writeln('**HSE**: $_hseCategory');
    return b.toString();
  }

  // ---------- Sauvegarde Firestore + ouverture éditeur ----------

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final Map<String, dynamic>? args = _routeArgs(context);
    String? collectionName =
        widget.collectionName ?? args?['collectionName'] as String?;
    final Color? baseColor =
        widget.baseColor ?? args?['baseColor'] as Color?;
    final String rubriqueTitle = _effectiveRubriqueTitle;

    if (collectionName == null || collectionName.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              "Impossible d'enregistrer : collection/dossier introuvable.",
            ),
          ),
        );
      }
      return;
    }

    try {
      final FirebaseFirestore db = FirebaseFirestore.instance;

      // 1) Créer la rubrique dans le dossier
      final rubriqueRef = await db.collection(collectionName).add(<String, dynamic>{
        'title': rubriqueTitle,
        'archived': false,
        'deleted': false,
        'createdAt': Timestamp.now(),
      });

      // 2) Créer l'item "Near Miss"
      final String title =
          'Presqu-accident - ${MaterialLocalizations.of(context).formatMediumDate(_date)}';
      final String content = _toMarkdown();
      final String employeeFullName =
          '${_prenomCtrl.text.trim()} ${_nomCtrl.text.trim()}'.trim();

      final itemRef =
          await db.collection('$collectionName/${rubriqueRef.id}/items').add(
        <String, dynamic>{
          'title': title,
          'content': content,
          'type': 'near_miss',
          'archived': false,
          'deleted': false,
          'createdAt': Timestamp.now(),
          'employeeId': _employeeId,
          'employeeFullName':
              employeeFullName.isEmpty ? null : employeeFullName,
          'service': _serviceCtrl.text.trim().isEmpty
              ? null
              : _serviceCtrl.text.trim(),
        },
      );

      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute<Widget>(
          builder: (_) => NoteEditScreen(
            initialTitle: title,
            initialContent: content,
            baseColor:
                baseColor ?? Theme.of(context).colorScheme.primary,
            onSave: (String newTitle, String newContent) async {
              await FirestoreService().updateItemInRubrique(
                parentCollection: collectionName!,
                rubriqueId: rubriqueRef.id,
                itemId: itemRef.id,
                newTitle: newTitle,
                newContent: newContent,
              );
            },
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Erreur d'enregistrement : $e")),
        );
      }
    }
  }

  // ---------- Export PDF + Email ----------

  String _sanitizePdfText(String input) {
    return input
        .replaceAll('’', "'")
        .replaceAll('‘', "'")
        .replaceAll('“', '"')
        .replaceAll('”', '"');
  }

  Future<void> _exportToPdfAndSend() async {
    try {
      final pdf = pw.Document();
      final pw.TextStyle titleStyle = pw.TextStyle(
        fontSize: 18,
        fontWeight: pw.FontWeight.bold,
      );
      final pw.TextStyle sectionStyle = pw.TextStyle(
        fontSize: 14,
        fontWeight: pw.FontWeight.bold,
      );
      final pw.TextStyle bodyStyle = const pw.TextStyle(fontSize: 11);

      String t(String s) => _sanitizePdfText(s);

      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(24),
          build: (pw.Context ctx) => <pw.Widget>[
            pw.Text(t("Formulaire presqu'accident"), style: titleStyle),
            pw.SizedBox(height: 12),

            // Identité
            pw.Text(t('Identité'), style: sectionStyle),
            pw.SizedBox(height: 4),
            pw.Text(t('Nom : ${_nomCtrl.text.trim()}'), style: bodyStyle),
            pw.Text(t('Prénom : ${_prenomCtrl.text.trim()}'),
                style: bodyStyle),
            pw.Text(t('Service : ${_serviceCtrl.text.trim()}'),
                style: bodyStyle),
            pw.Text(
              t('Date : ${MaterialLocalizations.of(context).formatMediumDate(_date)}'),
              style: bodyStyle,
            ),
            pw.SizedBox(height: 12),

            // Lieu du précurseur
            pw.Text(t('Lieu du précurseur'), style: sectionStyle),
            pw.SizedBox(height: 4),
            pw.Text(
              t(_selectedPlace == null
                  ? '-'
                  : _placeLabels[_selectedPlace!]),
              style: bodyStyle,
            ),
            pw.SizedBox(height: 12),

            // Précurseur signalé
            pw.Text(t('Précurseur signalé'), style: sectionStyle),
            pw.SizedBox(height: 4),
            pw.Text(
              t(_precurseurSignaleCtrl.text.trim().isEmpty
                  ? '-'
                  : _precurseurSignaleCtrl.text.trim()),
              style: bodyStyle,
            ),
            pw.SizedBox(height: 12),

            // Actions de prévention
            pw.Text(
              t('Proposition d’actions de prévention'),
              style: sectionStyle,
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              t(_actionsPreventionCtrl.text.trim().isEmpty
                  ? '-'
                  : _actionsPreventionCtrl.text.trim()),
              style: bodyStyle,
            ),
            pw.SizedBox(height: 12),

            // PDCA / HSE
            pw.Text(
              t('PDCA : $_pdcaStep'),
              style: bodyStyle,
            ),
            pw.Text(
              t('HSE : $_hseCategory'),
              style: bodyStyle,
            ),
          ],
        ),
      );

      final Directory dir = await getTemporaryDirectory();
      final File file = File(
        '${dir.path}/presqu_accident_${DateTime.now().millisecondsSinceEpoch}.pdf',
      );
      await file.writeAsBytes(await pdf.save());

      if (!mounted) return;

      await EmailService.instance.sendEmail(
        context: context,
        to: '',
        subject:
            "Presqu-accident - ${MaterialLocalizations.of(context).formatMediumDate(_date)}",
        body: '',
        attachments: <File>[file],
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur export PDF presqu-accident : $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Formulaire presqu-accident'),
        actions: <Widget>[
          IconButton(
            icon: const Icon(Icons.picture_as_pdf),
            tooltip: 'Exporter en PDF',
            onPressed: _exportToPdfAndSend,
          ),
          IconButton(
            icon: const Icon(Icons.save_rounded),
            onPressed: _save,
            tooltip: 'Enregistrer',
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            // Identité
            _SectionCard(
              title: 'Identité',
              child: Column(
                children: <Widget>[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _pickEmployee,
                      icon: const Icon(Icons.person_search),
                      label: const Text(
                        'Choisir dans la liste des salariés',
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: TextFormField(
                          controller: _nomCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Nom',
                            border: OutlineInputBorder(),
                          ),
                          validator: (String? v) =>
                              (v == null || v.trim().isEmpty)
                                  ? 'Obligatoire'
                                  : null,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _prenomCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Prénom',
                            border: OutlineInputBorder(),
                          ),
                          validator: (String? v) =>
                              (v == null || v.trim().isEmpty)
                                  ? 'Obligatoire'
                                  : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: TextFormField(
                          controller: _serviceCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Service',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: InkWell(
                          onTap: () async {
                            final DateTime now = DateTime.now();
                            final DateTime? picked =
                                await showDatePicker(
                              context: context,
                              initialDate: _date,
                              firstDate: DateTime(now.year - 5),
                              lastDate: DateTime(now.year + 5),
                            );
                            if (picked != null) {
                              setState(() => _date = picked);
                            }
                          },
                          child: InputDecorator(
                            decoration: const InputDecoration(
                              labelText: 'Date',
                              border: OutlineInputBorder(),
                            ),
                            child: Text(
                              MaterialLocalizations.of(context)
                                  .formatMediumDate(_date),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Lieu du précurseur
            _SectionCard(
              title: 'Lieu du précurseur',
              actions: <Widget>[
                IconButton(
                  onPressed: _editPlaceLabels,
                  icon: const Icon(Icons.edit_rounded),
                  tooltip: 'Éditer les libellés',
                ),
              ],
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children:
                    List<Widget>.generate(_placeLabels.length, (int i) {
                  final bool selected = _selectedPlace == i;
                  return ChoiceChip(
                    label: Text(_placeLabels[i]),
                    selected: selected,
                    onSelected: (_) =>
                        setState(() => _selectedPlace = i),
                  );
                }),
              ),
            ),
            const SizedBox(height: 16),

            // Précurseur signalé
            _SectionCard(
              title: 'Précurseur signalé',
              child: TextFormField(
                controller: _precurseurSignaleCtrl,
                minLines: 4,
                maxLines: null,
                decoration: const InputDecoration(
                  hintText: 'Décrire le précurseur observé...',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Actions de prévention
            _SectionCard(
              title: 'Proposition d’actions de prévention',
              child: TextFormField(
                controller: _actionsPreventionCtrl,
                minLines: 4,
                maxLines: null,
                decoration: const InputDecoration(
                  hintText:
                      'Proposer des actions de prévention concrètes...',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // PDCA / HSE
            Row(
              children: <Widget>[
                Expanded(
                  child: _SectionCard(
                    title: 'PDCA',
                    child: DropdownButtonFormField<String>(
                      value: _pdcaStep,
                      items: const <DropdownMenuItem<String>>[
                        DropdownMenuItem<String>(
                          value: 'Plan',
                          child: Text('Plan'),
                        ),
                        DropdownMenuItem<String>(
                          value: 'Do',
                          child: Text('Do'),
                        ),
                        DropdownMenuItem<String>(
                          value: 'Check',
                          child: Text('Check'),
                        ),
                        DropdownMenuItem<String>(
                          value: 'Act',
                          child: Text('Act'),
                        ),
                      ],
                      onChanged: (String? v) =>
                          setState(() => _pdcaStep = v ?? 'Plan'),
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _SectionCard(
                    title: 'HSE',
                    child: DropdownButtonFormField<String>(
                      value: _hseCategory,
                      items: const <DropdownMenuItem<String>>[
                        DropdownMenuItem<String>(
                          value: 'Sécurité',
                          child: Text('Sécurité'),
                        ),
                        DropdownMenuItem<String>(
                          value: 'Hygiène',
                          child: Text('Hygiène'),
                        ),
                        DropdownMenuItem<String>(
                          value: 'Environnement',
                          child: Text('Environnement'),
                        ),
                      ],
                      onChanged: (String? v) =>
                          setState(() => _hseCategory = v ?? 'Sécurité'),
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 32),

            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.save_rounded),
                label: const Text('Enregistrer dans la rubrique'),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Future<void> _editPlaceLabels() async {
    final List<String> temp = List<String>.from(_placeLabels);
    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) {
        return AlertDialog(
          title: const Text('Éditer les libellés des places'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                for (int i = 0; i < temp.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: TextFormField(
                      initialValue: temp[i],
                      decoration: InputDecoration(
                        labelText: 'Place ${i + 1}',
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (String v) => temp[i] =
                          v.trim().isEmpty ? 'Place ${i + 1}' : v,
                    ),
                  ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                setState(() => _placeLabels = temp);
              },
              child: const Text('Enregistrer'),
            ),
          ],
        );
      },
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final Widget child;
  final List<Widget>? actions;
  const _SectionCard({
    required this.title,
    required this.child,
    this.actions,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: Theme.of(context).colorScheme.outlineVariant,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (actions != null) ...actions!,
              ],
            ),
            const SizedBox(height: 8),
            child,
          ],
        ),
      ),
    );
  }
}
