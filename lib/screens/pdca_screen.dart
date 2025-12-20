import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../services/email_service.dart';
import '../widgets/na_app_bar.dart';

class PdcaScreen extends StatefulWidget {
  final DocumentReference<Map<String, dynamic>> docRef;
  final Color baseColor;

  const PdcaScreen({
    super.key,
    required this.docRef,
    required this.baseColor,
  });

  @override
  State<PdcaScreen> createState() => _PdcaScreenState();
}

class _PdcaScreenState extends State<PdcaScreen> {
  List<_PdcaRow> _rows = [];
  bool _loading = true;
  final DateFormat _dateFmt = DateFormat('dd/MM/yyyy');

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final snap = await widget.docRef.get();
    final data = snap.data() ?? <String, dynamic>{};
    final rows = (data['rows'] as List? ?? const []).cast<Map?>();

    _rows = rows
        .map(
          (e) => _PdcaRow(
            text: TextEditingController(
              text: (e?['text'] ?? '').toString(),
            ),
            responsible: TextEditingController(
              text: (e?['responsable'] ?? e?['responsible'] ?? '').toString(),
            ),
            // compatibilité : si ancienne clé "date" existe, on l’utilise
            startDate: (e?['dateDebut'] as Timestamp?)?.toDate() ??
                (e?['date'] as Timestamp?)?.toDate(),
            endDate: (e?['dateFin'] as Timestamp?)?.toDate() ??
                (e?['date'] as Timestamp?)?.toDate(),
            done: (e?['done'] as bool?) ?? false,
          ),
        )
        .toList();

    if (_rows.isEmpty) {
      _rows.add(
        _PdcaRow(
          text: TextEditingController(),
          responsible: TextEditingController(),
          startDate: null,
          endDate: null,
          done: false,
        ),
      );
    }

    setState(() => _loading = false);
  }

  Future<void> _save() async {
    await widget.docRef.set(
      <String, dynamic>{
        'type': 'pdca',
        'rows': _rows
            .map(
              (r) => <String, dynamic>{
                'text': r.text.text,
                'responsable': r.responsible.text,
                'dateDebut': r.startDate == null
                    ? null
                    : Timestamp.fromDate(r.startDate!),
                'dateFin': r.endDate == null
                    ? null
                    : Timestamp.fromDate(r.endDate!),
                'done': r.done,
              },
            )
            .toList(),
      },
      SetOptions(merge: true),
    );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('PDCA enregistré'),
        ),
      );
    }
  }

  void _addLine() {
    setState(() {
      _rows.add(
        _PdcaRow(
          text: TextEditingController(),
          responsible: TextEditingController(),
          startDate: null,
          endDate: null,
          done: false,
        ),
      );
    });
  }

  void _removeLine(int index) {
    setState(() => _rows.removeAt(index));
  }

  Future<void> _pickStartDate(int index) async {
    final now = DateTime.now();
    final DateTime baseDate =
        _rows[index].startDate ?? _rows[index].endDate ?? now;

    final DateTime? selected = await showDatePicker(
      context: context,
      initialDate: baseDate,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 5),
      locale: const Locale('fr', 'FR'),
    );

    if (selected != null) {
      setState(() => _rows[index].startDate = selected);
    }
  }

  Future<void> _pickEndDate(int index) async {
    final now = DateTime.now();
    final DateTime baseDate =
        _rows[index].endDate ?? _rows[index].startDate ?? now;

    final DateTime? selected = await showDatePicker(
      context: context,
      initialDate: baseDate,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 5),
      locale: const Locale('fr', 'FR'),
    );

    if (selected != null) {
      setState(() => _rows[index].endDate = selected);
    }
  }

  // =======================================================================
  //  SANITISATION TEXTE POUR LE PDF (apostrophes / guillemets)
  // =======================================================================

  String _sanitizePdfText(String input) {
    return input
        .replaceAll('’', "'") // apostrophe typographique → '
        .replaceAll('‘', "'") // apostrophe ouvrante → '
        .replaceAll('“', '"') // guillemet ouvrant → "
        .replaceAll('”', '"'); // guillemet fermant → "
  }

  // =======================================================================
  //  EXPORT PDF + ENVOI PAR MAIL
  // =======================================================================

  Future<void> _exportToPdfAndSend() async {
    try {
      final pdf = pw.Document();

      // Prépare les données du tableau pour le PDF
      final List<List<String>> pdfRows = _rows.map((r) {
        final action = _sanitizePdfText(r.text.text);
        final resp = _sanitizePdfText(r.responsible.text);
        final deb = _sanitizePdfText(
          r.startDate == null ? '' : _dateFmt.format(r.startDate!),
        );
        final fin = _sanitizePdfText(
          r.endDate == null ? '' : _dateFmt.format(r.endDate!),
        );
        final ok = _sanitizePdfText(r.done ? 'X' : '');
        return <String>[action, resp, deb, fin, ok];
      }).toList();

      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(24),
          build: (pw.Context ctx) {
            return <pw.Widget>[
              pw.Text(
                _sanitizePdfText('Plan d\'actions PDCA'),
                style: pw.TextStyle(
                  fontSize: 18,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 12),
              pw.Table(
                border: pw.TableBorder.all(
                  color: PdfColors.grey,
                  width: 0.5,
                ),
                columnWidths: <int, pw.TableColumnWidth>{
                  0: const pw.FlexColumnWidth(3), // Action
                  1: const pw.FlexColumnWidth(2), // Responsable
                  2: const pw.FlexColumnWidth(1.4), // Début
                  3: const pw.FlexColumnWidth(1.4), // Fin
                  4: const pw.FlexColumnWidth(0.8), // OK
                },
                children: <pw.TableRow>[
                  // Ligne d’en-tête
                  pw.TableRow(
                    decoration: const pw.BoxDecoration(
                      color: PdfColors.grey300,
                    ),
                    children: <pw.Widget>[
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(4),
                        child: pw.Text(
                          _sanitizePdfText('Action'),
                          style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 10,
                          ),
                        ),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(4),
                        child: pw.Text(
                          _sanitizePdfText('Responsable'),
                          style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 10,
                          ),
                        ),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(4),
                        child: pw.Text(
                          _sanitizePdfText('Début'),
                          style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 10,
                          ),
                        ),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(4),
                        child: pw.Text(
                          _sanitizePdfText('Fin'),
                          style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 10,
                          ),
                        ),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(4),
                        child: pw.Text(
                          _sanitizePdfText('OK'),
                          style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 10,
                          ),
                          textAlign: pw.TextAlign.center,
                        ),
                      ),
                    ],
                  ),
                  // Lignes de données
                  ...pdfRows.map(
                    (row) => pw.TableRow(
                      children: <pw.Widget>[
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(4),
                          child: pw.Text(
                            row[0],
                            style: const pw.TextStyle(fontSize: 9),
                          ),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(4),
                          child: pw.Text(
                            row[1],
                            style: const pw.TextStyle(fontSize: 9),
                          ),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(4),
                          child: pw.Text(
                            row[2],
                            style: const pw.TextStyle(fontSize: 9),
                          ),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(4),
                          child: pw.Text(
                            row[3],
                            style: const pw.TextStyle(fontSize: 9),
                          ),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(4),
                          child: pw.Text(
                            row[4],
                            style: const pw.TextStyle(fontSize: 9),
                            textAlign: pw.TextAlign.center,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ];
          },
        ),
      );

      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/pdca_${DateTime.now().millisecondsSinceEpoch}.pdf',
      );
      await file.writeAsBytes(await pdf.save());

      if (!mounted) return;

      await EmailService.instance.sendEmail(
        context: context,
        to: '',
        subject: 'PDCA',
        body: '',
        attachments: <File>[file],
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Erreur export PDF PDCA : $e'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final Color base = widget.baseColor;
    final bool isPortrait =
        MediaQuery.of(context).orientation == Orientation.portrait;

    if (_loading) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    return Scaffold(
      appBar: NAAppBar(
        title: 'PDCA',
        backgroundColor: base,
        foregroundColor: Colors.white,
        actions: <Widget>[
          IconButton(
            tooltip: 'Exporter en PDF',
            icon: const Icon(Icons.picture_as_pdf),
            onPressed: _exportToPdfAndSend,
          ),
          IconButton(
            tooltip: 'Enregistrer',
            icon: const Icon(Icons.save_outlined),
            onPressed: _save,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: base,
        onPressed: _addLine,
        tooltip: 'Ajouter une ligne',
        child: const Icon(
          Icons.add,
          color: Colors.white,
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            return ListView.builder(
              itemCount: _rows.length,
              itemBuilder: (BuildContext context, int i) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: isPortrait
                      ? _buildPortraitRow(i)
                      : _buildLandscapeRow(i),
                );
              },
            );
          },
        ),
      ),
    );
  }

  /// Ligne en mode PAYSAGE
  Widget _buildLandscapeRow(int i) {
    final _PdcaRow r = _rows[i];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // Grand cadre : tâche
        Expanded(
          flex: 4,
          child: TextField(
            controller: r.text,
            minLines: 1,
            maxLines: null,
            decoration: const InputDecoration(
              labelText: 'Tâche',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        const SizedBox(width: 8),
        // Responsable (complet en paysage)
        Expanded(
          flex: 3,
          child: TextField(
            controller: r.responsible,
            minLines: 1,
            maxLines: 1,
            decoration: const InputDecoration(
              labelText: 'Responsable',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        const SizedBox(width: 8),
        // Dates début / fin
        SizedBox(
          width: 150,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextField(
                controller: TextEditingController(
                  text: r.startDate == null
                      ? ''
                      : _dateFmt.format(r.startDate!),
                ),
                readOnly: true,
                decoration: InputDecoration(
                  labelText: 'Début',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.calendar_today_outlined),
                    onPressed: () => _pickStartDate(i),
                  ),
                ),
                onTap: () => _pickStartDate(i),
              ),
              const SizedBox(height: 4),
              TextField(
                controller: TextEditingController(
                  text: r.endDate == null
                      ? ''
                      : _dateFmt.format(r.endDate!),
                ),
                readOnly: true,
                decoration: InputDecoration(
                  labelText: 'Fin',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.calendar_today_outlined),
                    onPressed: () => _pickEndDate(i),
                  ),
                ),
                onTap: () => _pickEndDate(i),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        // Validation + suppression
        Column(
          children: <Widget>[
            Checkbox(
              value: r.done,
              onChanged: (bool? v) {
                setState(() => r.done = v ?? false);
              },
            ),
            IconButton(
              tooltip: 'Supprimer la ligne',
              icon: const Icon(Icons.remove_circle_outline),
              onPressed: () => _removeLine(i),
            ),
          ],
        ),
      ],
    );
  }

  /// Ligne en mode PORTRAIT
  Widget _buildPortraitRow(int i) {
    final _PdcaRow r = _rows[i];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // Action : prend le plus de place possible
        Expanded(
          flex: 5,
          child: TextField(
            controller: r.text,
            minLines: 3,
            maxLines: null,
            decoration: const InputDecoration(
              labelText: 'Action',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        const SizedBox(width: 8),
        // Colonne de 3 encadrés : Resp / Début / Fin
        SizedBox(
          width: 150,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextField(
                controller: r.responsible,
                minLines: 1,
                maxLines: 1,
                decoration: const InputDecoration(
                  labelText: 'Resp',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 4),
              TextField(
                controller: TextEditingController(
                  text: r.startDate == null
                      ? ''
                      : _dateFmt.format(r.startDate!),
                ),
                readOnly: true,
                decoration: InputDecoration(
                  labelText: 'Début',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.calendar_today_outlined),
                    onPressed: () => _pickStartDate(i),
                  ),
                ),
                onTap: () => _pickStartDate(i),
              ),
              const SizedBox(height: 4),
              TextField(
                controller: TextEditingController(
                  text: r.endDate == null
                      ? ''
                      : _dateFmt.format(r.endDate!),
                ),
                readOnly: true,
                decoration: InputDecoration(
                  labelText: 'Fin',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.calendar_today_outlined),
                    onPressed: () => _pickEndDate(i),
                  ),
                ),
                onTap: () => _pickEndDate(i),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        // Validation + suppression
        Column(
          children: <Widget>[
            Checkbox(
              value: r.done,
              onChanged: (bool? v) {
                setState(() => r.done = v ?? false);
              },
            ),
            IconButton(
              tooltip: 'Supprimer la ligne',
              icon: const Icon(Icons.remove_circle_outline),
              onPressed: () => _removeLine(i),
            ),
          ],
        ),
      ],
    );
  }
}

class _PdcaRow {
  final TextEditingController text;
  final TextEditingController responsible;
  DateTime? startDate;
  DateTime? endDate;
  bool done;

  _PdcaRow({
    required this.text,
    required this.responsible,
    required this.startDate,
    required this.endDate,
    required this.done,
  });
}
