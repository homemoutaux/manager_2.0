// lib/screens/table_sheet_screen.dart
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../services/email_service.dart';
import '../widgets/na_app_bar.dart';

class TableSheetScreen extends StatefulWidget {
  final DocumentReference<Map<String, dynamic>> docRef;
  final Color baseColor;

  const TableSheetScreen({
    super.key,
    required this.docRef,
    required this.baseColor,
  });

  @override
  State<TableSheetScreen> createState() => _TableSheetScreenState();
}

class _TableSheetScreenState extends State<TableSheetScreen> {
  bool _loading = true;
  bool _saving = false;

  String _title = 'Tableau';
  String _chartTitle = 'Titre du graphique';

  /// 'cols' => colonnes en abscisse, 'rows' => lignes en abscisse
  String _chartXAxis = 'cols';

  /// true = on affiche la page Graphique, false = page Tableau
  bool _showChart = false;

  /// Représentation interne : liste de lignes, chaque ligne = liste de cellules (String).
  List<List<String>> _rows = <List<String>>[
    <String>[''],
  ];

  late TextEditingController _chartTitleController;

  Timer? _saveTimer;

  /// Clé pour capturer le tableau complet en image (PDF)
  final GlobalKey _tableKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _chartTitleController = TextEditingController(text: _chartTitle);
    _load();
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _chartTitleController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final snap = await widget.docRef.get();
      final data = snap.data();

      if (data != null) {
        _title = (data['title'] as String?) ?? _title;

        final rawRows = data['rows'];
        if (rawRows is List && rawRows.isNotEmpty) {
          final tmp = <List<String>>[];

          for (final r in rawRows) {
            // Nouveau format : { "cells": [ ... ] }
            if (r is Map && r['cells'] is List) {
              final cellsList = (r['cells'] as List)
                  .map((e) => (e ?? '').toString())
                  .toList();
              tmp.add(cellsList);
            }
            // Ancien format (si jamais) : [ ... ]
            else if (r is List) {
              tmp.add(r.map((e) => (e ?? '').toString()).toList());
            } else if (r != null) {
              tmp.add(<String>[(r).toString()]);
            }
          }

          if (tmp.isNotEmpty) {
            // normalisation : même nb de colonnes pour toutes les lignes
            int maxCols = 1;
            for (final r in tmp) {
              if (r.length > maxCols) maxCols = r.length;
            }
            for (final r in tmp) {
              while (r.length < maxCols) {
                r.add('');
              }
              if (r.isEmpty) r.add('');
            }
            _rows = tmp;
          }
        }

        _chartTitle = (data['chartTitle'] as String?) ?? _chartTitle;
        final axis = (data['chartXAxis'] as String?) ?? 'cols';
        _chartXAxis = (axis == 'rows') ? 'rows' : 'cols';
      }

      _ensureMinSize();

      _chartTitleController.text = _chartTitle;
    } catch (_) {
      // en cas d'erreur on garde les valeurs par défaut
    }

    if (mounted) {
      setState(() {
        _loading = false;
      });
    }
  }

  void _ensureMinSize() {
    if (_rows.isEmpty) {
      _rows = <List<String>>[
        <String>[''],
      ];
    }
    for (final r in _rows) {
      if (r.isEmpty) {
        r.add('');
      }
    }
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 800), () {
      _save();
    });
  }

  Future<void> _save() async {
    _ensureMinSize();
    setState(() => _saving = true);
    try {
      // Conversion en format Firestore compatible :
      // rows = [ { "cells": [...] }, { "cells": [...] }, ... ]
      final rowsForFirestore = _rows
          .map(
            (r) => <String, dynamic>{
              'cells': List<String>.from(r),
            },
          )
          .toList();

      await widget.docRef.set(
        <String, dynamic>{
          'title': _title,
          'type': 'table',
          'rows': rowsForFirestore,
          'chartTitle': _chartTitle,
          'chartXAxis': _chartXAxis,
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Erreur d'enregistrement du tableau : $e"),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  int get _rowCount => _rows.length;
  int get _colCount => _rows.isNotEmpty ? _rows.first.length : 0;

  void _addRow() {
    setState(() {
      final cols = _colCount == 0 ? 1 : _colCount;
      _rows.add(List<String>.generate(cols, (_) => ''));
      _ensureMinSize();
    });
    _scheduleSave();
  }

  void _removeRow() {
    if (_rowCount <= 1) return; // minimum 1 ligne
    setState(() {
      _rows.removeLast();
      _ensureMinSize();
    });
    _scheduleSave();
  }

  void _addColumn() {
    setState(() {
      if (_rows.isEmpty) {
        _rows = <List<String>>[
          <String>[''],
        ];
      } else {
        for (final r in _rows) {
          r.add('');
        }
      }
      _ensureMinSize();
    });
    _scheduleSave();
  }

  void _removeColumn() {
    if (_colCount <= 1) return; // minimum 1 colonne
    setState(() {
      for (final r in _rows) {
        if (r.isNotEmpty) {
          r.removeLast();
        }
      }
      _ensureMinSize();
    });
    _scheduleSave();
  }

  Future<void> _renameTable() async {
    final ctrl = TextEditingController(text: _title);
    final newTitle = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Renommer le tableau'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            labelText: 'Titre',
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, ctrl.text.trim()),
            child: const Text('Valider'),
          ),
        ],
      ),
    );
    if (newTitle != null && newTitle.isNotEmpty) {
      setState(() {
        _title = newTitle;
      });
      _scheduleSave();
    }
  }

  Widget _buildCell(int row, int col) {
    return Padding(
      padding: const EdgeInsets.all(4),
      child: TextFormField(
        initialValue: _rows[row][col],
        onChanged: (String v) {
          _rows[row][col] = v;
          _scheduleSave();
        },
        minLines: 1,
        maxLines: null,
        keyboardType: TextInputType.text,
        decoration: const InputDecoration(
          isDense: true,
          border: OutlineInputBorder(),
          contentPadding: EdgeInsets.symmetric(vertical: 8, horizontal: 8),
        ),
        style: const TextStyle(fontSize: 14),
      ),
    );
  }

  double _parseDouble(String s) {
    if (s.isEmpty) return 0;
    final normalized = s.replaceAll(',', '.');
    return double.tryParse(normalized) ?? 0;
  }

  // ---------- EXPORT PDF (capture du tableau complet) ----------

  Future<Uint8List?> _captureTableAsPng() async {
    final RenderRepaintBoundary? boundary =
        _tableKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;

    if (boundary == null) return null;

    if (boundary.debugNeedsPaint) {
      await Future.delayed(const Duration(milliseconds: 20));
    }

    final ui.Image image = await boundary.toImage(pixelRatio: 3.0);
    final ByteData? byteData =
        await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) return null;
    return byteData.buffer.asUint8List();
  }

  Future<void> _exportPdfAndSend() async {
    try {
      final Uint8List? pngBytes = await _captureTableAsPng();
      if (pngBytes == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Impossible de capturer le tableau.'),
            ),
          );
        }
        return;
      }

      final pdf = pw.Document();
      final image = pw.MemoryImage(pngBytes);

      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(16),
          build: (pw.Context ctx) => pw.Center(
            child: pw.FittedBox(
              fit: pw.BoxFit.contain,
              child: pw.Image(image),
            ),
          ),
        ),
      );

      final Directory dir = await getTemporaryDirectory();
      final File file = File(
        '${dir.path}/tableau_${DateTime.now().millisecondsSinceEpoch}.pdf',
      );
      await file.writeAsBytes(await pdf.save());

      if (!mounted) return;

      await EmailService.instance.sendEmail(
        context: context,
        to: '',
        subject: _title,
        body: '',
        attachments: <File>[file],
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur export PDF : $e')),
      );
    }
  }

  // ---------- CHART ----------

  Widget _buildChartArea() {
    if (_rowCount < 2 || _colCount < 2) {
      return const Center(
        child: Text(
          'Remplis au minimum 2 lignes et 2 colonnes \navec des valeurs numériques pour afficher un graphique.',
          textAlign: TextAlign.center,
        ),
      );
    }

    final int rowCount = _rowCount;
    final int colCount = _colCount;

    late final List<String> xLabels;
    late final List<String> seriesNames;
    late final List<List<double>> seriesValues;

    if (_chartXAxis == 'cols') {
      if (colCount < 2 || rowCount < 2) {
        return const Center(child: Text('Pas assez de données pour le graphique.'));
      }

      xLabels = <String>[];
      for (int c = 1; c < colCount; c++) {
        xLabels.add(_rows[0][c]);
      }

      seriesNames = <String>[];
      seriesValues = <List<double>>[];
      for (int r = 1; r < rowCount; r++) {
        seriesNames.add(_rows[r][0]);
        final vals = <double>[];
        for (int c = 1; c < colCount; c++) {
          vals.add(_parseDouble(_rows[r][c]));
        }
        seriesValues.add(vals);
      }
    } else {
      if (colCount < 2 || rowCount < 2) {
        return const Center(child: Text('Pas assez de données pour le graphique.'));
      }

      xLabels = <String>[];
      for (int r = 1; r < rowCount; r++) {
        xLabels.add(_rows[r][0]);
      }

      seriesNames = <String>[];
      seriesValues = <List<double>>[];
      for (int c = 1; c < colCount; c++) {
        seriesNames.add(_rows[0][c]);
        final vals = <double>[];
        for (int r = 1; r < rowCount; r++) {
          vals.add(_parseDouble(_rows[r][c]));
        }
        seriesValues.add(vals);
      }
    }

    if (xLabels.isEmpty || seriesNames.isEmpty) {
      return const Center(
          child: Text('Aucune donnée exploitable pour le graphique.'));
    }

    final List<Color> seriesColors = List<Color>.generate(
      seriesNames.length,
      (int i) => Colors.primaries[i % Colors.primaries.length],
    );

    final List<BarChartGroupData> groups = <BarChartGroupData>[];
    double maxY = 0;

    for (int x = 0; x < xLabels.length; x++) {
      final List<BarChartRodData> rods = <BarChartRodData>[];
      for (int s = 0; s < seriesNames.length; s++) {
        final values = seriesValues[s];
        final double v = (x < values.length) ? values[x] : 0.0;
        if (v > maxY) maxY = v;
        rods.add(
          BarChartRodData(
            toY: v,
            width: 12,
            borderRadius: BorderRadius.circular(2),
            color: seriesColors[s],
          ),
        );
      }
      groups.add(
        BarChartGroupData(
          x: x,
          barRods: rods,
          barsSpace: 4,
        ),
      );
    }

    if (maxY <= 0) maxY = 1;

    double interval;
    if (maxY <= 4) {
      interval = 1;
    } else {
      interval = maxY / 4;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SizedBox(
          height: 260,
          child: BarChart(
            BarChartData(
              maxY: maxY * 1.2,
              barGroups: groups,
              gridData: FlGridData(show: true),
              borderData: FlBorderData(show: true),
              barTouchData: BarTouchData(enabled: true),
              alignment: BarChartAlignment.spaceAround,
              titlesData: FlTitlesData(
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    getTitlesWidget: (double value, TitleMeta meta) {
                      final i = value.toInt();
                      if (i < 0 || i >= xLabels.length) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          xLabels[i],
                          style: const TextStyle(fontSize: 10),
                        ),
                      );
                    },
                  ),
                ),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 40,
                    interval: interval,
                    getTitlesWidget: (double value, TitleMeta meta) {
                      if (value < 0) return const SizedBox.shrink();
                      return Text(
                        value.toInt().toString(),
                        style: const TextStyle(fontSize: 10),
                      );
                    },
                  ),
                ),
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 4,
          children: List<Widget>.generate(seriesNames.length, (int i) {
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 12,
                  height: 12,
                  color: seriesColors[i],
                ),
                const SizedBox(width: 4),
                Text(
                  seriesNames[i].isEmpty ? 'Série ${i + 1}' : seriesNames[i],
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            );
          }),
        ),
      ],
    );
  }

  Widget _buildTablePage() {
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.all(8),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: <Widget>[
              FilledButton.tonalIcon(
                onPressed: _addRow,
                icon: const Icon(Icons.add),
                label: const Text('Ligne +'),
              ),
              FilledButton.tonalIcon(
                onPressed: _rowCount > 1 ? _removeRow : null,
                icon: const Icon(Icons.remove),
                label: const Text('Ligne -'),
              ),
              const SizedBox(width: 12),
              FilledButton.tonalIcon(
                onPressed: _addColumn,
                icon: const Icon(Icons.add),
                label: const Text('Colonne +'),
              ),
              FilledButton.tonalIcon(
                onPressed: _colCount > 1 ? _removeColumn : null,
                icon: const Icon(Icons.remove),
                label: const Text('Colonne -'),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: RepaintBoundary(
                  key: _tableKey,
                  child: Table(
                    defaultColumnWidth: const IntrinsicColumnWidth(),
                    border: TableBorder.all(
                      color: Colors.grey.shade300,
                    ),
                    children: List<TableRow>.generate(
                      _rowCount,
                      (int r) => TableRow(
                        children: List<Widget>.generate(
                          _colCount,
                          (int c) => _buildCell(r, c),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildChartPage() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          TextField(
            controller: _chartTitleController,
            decoration: const InputDecoration(
              labelText: 'Titre du graphique',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (String v) {
              _chartTitle = v.trim();
              _scheduleSave();
            },
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              const Text('Axe des abscisses :'),
              const SizedBox(width: 8),
              Expanded(
                child: Row(
                  children: <Widget>[
                    Radio<String>(
                      value: 'cols',
                      groupValue: _chartXAxis,
                      onChanged: (String? v) {
                        if (v == null) return;
                        setState(() => _chartXAxis = v);
                        _scheduleSave();
                      },
                    ),
                    const Flexible(
                      child: Text(
                        'Colonnes (ligne 0 = X, colonne 0 = séries)',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Row(
            children: <Widget>[
              const SizedBox(width: 16),
              Expanded(
                child: Row(
                  children: <Widget>[
                    Radio<String>(
                      value: 'rows',
                      groupValue: _chartXAxis,
                      onChanged: (String? v) {
                        if (v == null) return;
                        setState(() => _chartXAxis = v);
                        _scheduleSave();
                      },
                    ),
                    const Flexible(
                      child:
                          Text('Lignes (colonne 0 = X, ligne 0 = séries)'),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _chartTitle.isEmpty ? 'Graphique' : _chartTitle,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _buildChartArea(),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Color color = widget.baseColor;

    return Scaffold(
      appBar: NAAppBar(
        title: _title,
        backgroundColor: color,
        foregroundColor: Colors.white,
        actions: <Widget>[
          IconButton(
            tooltip: 'Exporter en PDF',
            icon: const Icon(Icons.picture_as_pdf),
            onPressed: _exportPdfAndSend,
          ),
          IconButton(
            tooltip: 'Renommer',
            icon: const Icon(Icons.edit),
            onPressed: _renameTable,
          ),
          if (_saving)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Center(
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor:
                        AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: <Widget>[
                      const Text('Graphique'),
                      Switch(
                        value: _showChart,
                        onChanged: (bool v) {
                          setState(() => _showChart = v);
                        },
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: _showChart ? _buildChartPage() : _buildTablePage(),
                ),
              ],
            ),
    );
  }
}
