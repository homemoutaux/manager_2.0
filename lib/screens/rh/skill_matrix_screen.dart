// lib/screens/skill_matrix_screen.dart (grille de polycompétence)
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../services/email_service.dart';

/// Écran Grille de polycompétence
class PolyCompetenceScreen extends StatefulWidget {
  final DocumentReference<Map<String, dynamic>> docRef;
  final Color? color;

  const PolyCompetenceScreen({
    super.key,
    required this.docRef,
    this.color,
  });

  @override
  State<PolyCompetenceScreen> createState() => _PolyCompetenceScreenState();
}

class _PolyCompetenceScreenState extends State<PolyCompetenceScreen> {
  bool _loading = true;

  List<_Employee> employees = <_Employee>[];
  List<_Position> positions = <_Position>[];
  Map<String, Map<String, bool>> checks = <String, Map<String, bool>>{};

  /// Clé pour capturer la grille complète en image
  final GlobalKey _gridKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _id(String prefix) =>
      '${prefix}_${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(1 << 32)}';

  Future<void> _load() async {
    final snap = await widget.docRef.get();
    final Map<String, dynamic> data = snap.data() ?? <String, dynamic>{};

    final List<dynamic> empsRaw = (data['employees'] as List?) ?? const [];
    final List<dynamic> possRaw = (data['positions'] as List?) ?? const [];
    final Map<dynamic, dynamic> chkRaw =
        (data['checks'] as Map?) ?? const {};

    employees = <_Employee>[
      for (final e in empsRaw)
        _Employee(
          id: e['id'] as String,
          name: (e['name'] as String?)?.trim() ?? '',
        ),
    ];
    positions = <_Position>[
      for (final p in possRaw)
        _Position(
          id: p['id'] as String,
          label: (p['label'] as String?)?.trim() ?? '',
        ),
    ];

    checks = <String, Map<String, bool>>{};
    for (final entry in chkRaw.entries) {
      final String empId = entry.key.toString();
      final Map<String, bool> map = <String, bool>{};
      final Map<dynamic, dynamic>? posMap =
          entry.value as Map<dynamic, dynamic>?;
      if (posMap != null) {
        for (final e2 in posMap.entries) {
          map[e2.key.toString()] = e2.value == true;
        }
      }
      checks[empId] = map;
    }

    if (employees.isEmpty && positions.isEmpty && checks.isEmpty) {
      employees = <_Employee>[
        _Employee(id: _id('e'), name: 'Nom'),
        _Employee(id: _id('e'), name: 'Nom'),
        _Employee(id: _id('e'), name: 'Nom'),
      ];
      positions = <_Position>[
        _Position(id: _id('p'), label: 'Poste'),
        _Position(id: _id('p'), label: 'Poste'),
        _Position(id: _id('p'), label: 'Poste'),
        _Position(id: _id('p'), label: 'Poste'),
      ];
      for (final _Employee e in employees) {
        checks[e.id] = <String, bool>{};
        for (final _Position p in positions) {
          checks[e.id]![p.id] = false;
        }
      }
      await _persist();
    }

    setState(() => _loading = false);
  }

  Future<void> _persist() async {
    await widget.docRef.set(
      <String, dynamic>{
        'type': 'polycompetence',
        'employees': <Map<String, String>>[
          for (final _Employee e in employees) <String, String>{
            'id': e.id,
            'name': e.name,
          },
        ],
        'positions': <Map<String, String>>[
          for (final _Position p in positions) <String, String>{
            'id': p.id,
            'label': p.label,
          },
        ],
        'checks':
            checks.map((String empId, Map<String, bool> posMap) => MapEntry(empId, posMap)),
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
  }

  Future<void> _addEmployee() async {
    final String? name = await _promptText(
      context,
      title: 'Ajouter un salarié',
      label: 'Nom',
    );
    if (name == null) return;
    final _Employee e =
        _Employee(id: _id('e'), name: name.trim());
    setState(() {
      employees.add(e);
      checks[e.id] = <String, bool>{};
      for (final _Position p in positions) {
        checks[e.id]![p.id] = false;
      }
    });
    await _persist();
  }

  Future<void> _addPosition() async {
    final String? label = await _promptText(
      context,
      title: 'Ajouter un poste',
      label: 'Poste',
    );
    if (label == null) return;
    final _Position p =
        _Position(id: _id('p'), label: label.trim());
    setState(() {
      positions.add(p);
      for (final _Employee e in employees) {
        checks[e.id] ??= <String, bool>{};
        checks[e.id]![p.id] = false;
      }
    });
    await _persist();
  }

  Future<void> _renameEmployee(_Employee e) async {
    final String? name = await _promptText(
      context,
      title: 'Renommer le salarié',
      label: 'Nom',
      initial: e.name,
    );
    if (name == null) return;
    setState(() => e.name = name.trim());
    await _persist();
  }

  Future<void> _renamePosition(_Position p) async {
    final String? label = await _promptText(
      context,
      title: 'Renommer le poste',
      label: 'Poste',
      initial: p.label,
    );
    if (label == null) return;
    setState(() => p.label = label.trim());
    await _persist();
  }

  Future<void> _deleteEmployee(_Employee e) async {
    final bool ok =
        await _confirm(context, 'Supprimer le salarié "${e.name}" ?');
    if (!ok) return;
    setState(() {
      employees.removeWhere((x) => x.id == e.id);
      checks.remove(e.id);
    });
    await _persist();
  }

  Future<void> _deletePosition(_Position p) async {
    final bool ok =
        await _confirm(context, 'Supprimer le poste "${p.label}" ?');
    if (!ok) return;
    setState(() {
      positions.removeWhere((x) => x.id == p.id);
      for (final _Employee e in employees) {
        checks[e.id]?.remove(p.id);
      }
    });
    await _persist();
  }

  Future<void> _toggle(String empId, String posId, bool value) async {
    setState(() {
      checks[empId] ??= <String, bool>{};
      checks[empId]![posId] = value;
    });
    await widget.docRef.set(
      <String, dynamic>{
        'checks': <String, dynamic>{
          empId: <String, bool>{posId: value},
        },
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
  }

  // ---------- Capture + PDF ----------

  Future<Uint8List?> _captureGridAsPng() async {
    final RenderRepaintBoundary? boundary =
        _gridKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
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
      final Uint8List? pngBytes = await _captureGridAsPng();
      if (pngBytes == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Impossible de capturer la grille.'),
            ),
          );
        }
        return;
      }

      final pdf = pw.Document();
      final pw.ImageProvider image = pw.MemoryImage(pngBytes);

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
        '${dir.path}/polycompetence_${DateTime.now().millisecondsSinceEpoch}.pdf',
      );
      await file.writeAsBytes(await pdf.save());

      if (!mounted) return;

      await EmailService.instance.sendEmail(
        context: context,
        to: '',
        subject: 'Grille de polycompétence',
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

  @override
  Widget build(BuildContext context) {
    final Color base =
        widget.color ?? Theme.of(context).colorScheme.primary;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Grille de polycompétence'),
        backgroundColor: base,
        actions: <Widget>[
          IconButton(
            tooltip: 'Exporter en PDF',
            icon: const Icon(Icons.picture_as_pdf),
            onPressed: _exportPdfAndSend,
          ),
          IconButton(
            tooltip: 'Ajouter un poste',
            icon: const Icon(Icons.view_column),
            onPressed: _addPosition,
          ),
          IconButton(
            tooltip: 'Ajouter un salarié',
            icon: const Icon(Icons.person_add_alt_1),
            onPressed: _addEmployee,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _GridView(
              gridKey: _gridKey,
              employees: employees,
              positions: positions,
              checks: checks,
              onToggle: _toggle,
              onRenameEmployee: _renameEmployee,
              onDeleteEmployee: _deleteEmployee,
              onRenamePosition: _renamePosition,
              onDeletePosition: _deletePosition,
            ),
    );
  }
}

class _GridView extends StatelessWidget {
  final GlobalKey gridKey;
  final List<_Employee> employees;
  final List<_Position> positions;
  final Map<String, Map<String, bool>> checks;

  final Future<void> Function(String empId, String posId, bool value)
      onToggle;
  final Future<void> Function(_Employee e) onRenameEmployee;
  final Future<void> Function(_Employee e) onDeleteEmployee;
  final Future<void> Function(_Position p) onRenamePosition;
  final Future<void> Function(_Position p) onDeletePosition;

  const _GridView({
    required this.gridKey,
    required this.employees,
    required this.positions,
    required this.checks,
    required this.onToggle,
    required this.onRenameEmployee,
    required this.onDeleteEmployee,
    required this.onRenamePosition,
    required this.onDeletePosition,
  });

  @override
  Widget build(BuildContext context) {
    const double rowHeight = 44;
    const double nameColWidth = 160;
    const double cellWidth = 72;
    const double headerHeight = 100;

    return RepaintBoundary(
      key: gridKey,
      child: Column(
        children: <Widget>[
          SizedBox(
            height: headerHeight,
            child: Row(
              children: <Widget>[
                Container(
                  width: nameColWidth,
                  height: headerHeight,
                  alignment: Alignment.centerLeft,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8),
                  decoration: const BoxDecoration(
                    border: Border(
                      right: BorderSide(color: Colors.black26),
                      bottom: BorderSide(color: Colors.black26),
                    ),
                  ),
                  child: const Text(
                    'Nom',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: <Widget>[
                        for (final _Position p in positions)
                          Container(
                            width: cellWidth,
                            height: headerHeight,
                            decoration: const BoxDecoration(
                              border: Border(
                                right: BorderSide(color: Colors.black26),
                                bottom: BorderSide(color: Colors.black26),
                              ),
                            ),
                            child: InkWell(
                              onTap: () => onRenamePosition(p),
                              onLongPress: () => onDeletePosition(p),
                              child: Center(
                                child: RotatedBox(
                                  quarterTurns: 3,
                                  child: Text(
                                    p.label,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(
            height: 1,
            thickness: 1,
            color: Colors.black26,
          ),
          Expanded(
            child: Row(
              children: <Widget>[
                SizedBox(
                  width: nameColWidth,
                  child: ListView.builder(
                    itemCount: employees.length,
                    itemBuilder: (_, int i) {
                      final _Employee e = employees[i];
                      return Container(
                        height: rowHeight,
                        decoration: const BoxDecoration(
                          border: Border(
                            bottom: BorderSide(color: Colors.black26),
                            right: BorderSide(color: Colors.black26),
                          ),
                        ),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8),
                        alignment: Alignment.centerLeft,
                        child: InkWell(
                          onTap: () => onRenameEmployee(e),
                          onLongPress: () => onDeleteEmployee(e),
                          child: Text(
                            e.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 14),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: <Widget>[
                        for (final _Position p in positions)
                          SizedBox(
                            width: cellWidth,
                            child: ListView.builder(
                              itemCount: employees.length,
                              itemBuilder: (_, int row) {
                                final _Employee e =
                                    employees[row];
                                final bool value =
                                    (checks[e.id] ?? const <String, bool>{})[p.id] ==
                                        true;
                                return Container(
                                  height: rowHeight,
                                  decoration: const BoxDecoration(
                                    border: Border(
                                      bottom: BorderSide(
                                          color: Colors.black26),
                                      right: BorderSide(
                                          color: Colors.black26),
                                    ),
                                  ),
                                  child: Center(
                                    child: Checkbox(
                                      value: value,
                                      onChanged: (bool? v) =>
                                          onToggle(e.id, p.id, v == true),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Employee {
  final String id;
  String name;
  _Employee({required this.id, required this.name});
}

class _Position {
  final String id;
  String label;
  _Position({required this.id, required this.label});
}

// ---------- Helpers UI ----------

Future<String?> _promptText(
  BuildContext context, {
  required String title,
  required String label,
  String initial = '',
}) async {
  final TextEditingController ctrl =
      TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (_) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctrl,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        autofocus: true,
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        ElevatedButton(
          onPressed: () =>
              Navigator.pop(context, ctrl.text.trim()),
          child: const Text('OK'),
        ),
      ],
    ),
  ).then(
    (String? v) =>
        (v == null || v.trim().isEmpty) ? null : v.trim(),
  );
}

Future<bool> _confirm(BuildContext context, String msg) async {
  final bool? res = await showDialog<bool>(
    context: context,
    builder: (_) => AlertDialog(
      content: Text(msg),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Non'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Oui'),
        ),
      ],
    ),
  );
  return res == true;
}
