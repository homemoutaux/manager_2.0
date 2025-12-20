// lib/screens/draw_screen.dart
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../services/email_service.dart';
import '../widgets/drawing_canvas.dart';

class DrawScreen extends StatefulWidget {
  final bool initialGrid;
  final String? rubriqueId;
  final String? sousRubriqueId;

  const DrawScreen({
    super.key,
    this.initialGrid = true,
    this.rubriqueId,
    this.sousRubriqueId,
  });

  @override
  State<DrawScreen> createState() => _DrawScreenState();
}

class _DrawScreenState extends State<DrawScreen> {
  bool showGrid = true;
  double strokeWidth = 3.0;
  Color strokeColor = Colors.black;
  bool _dirty = false;

  final DrawingCanvasController controller = DrawingCanvasController();

  @override
  void initState() {
    super.initState();
    showGrid = widget.initialGrid;
  }

  Future<String?> _saveInternal() async {
    final Uint8List? png = await controller.exportPngBytes();
    if (png == null) return null;

    final Directory dir = await getApplicationDocumentsDirectory();
    final String fileName =
        'dessin_${DateTime.now().millisecondsSinceEpoch}.png';
    final File file = File('${dir.path}/$fileName');
    await file.writeAsBytes(png);
    return file.path;
  }

  Future<void> _saveAndClose() async {
    final String? path = await _saveInternal();
    if (!mounted) return;
    if (path == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Impossible d’enregistrer le dessin."),
        ),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Dessin sauvegardé.')),
    );
    Navigator.of(context).pop(path);
  }

  Future<bool> _confirmLeaveIfDirty() async {
    if (!_dirty) return true;
    final String? res = await showDialog<String>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('Quitter sans enregistrer ?'),
        content: const Text(
          'Tu as des modifications non enregistrées. Que souhaites-tu faire ?',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'cancel'),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'discard'),
            child: const Text('Ne pas enregistrer'),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(ctx, 'save'),
            icon: const Icon(Icons.save),
            label: const Text('Enregistrer'),
          ),
        ],
      ),
    );

    if (res == 'save') {
      await _saveAndClose();
      return false;
    }
    if (res == 'discard') {
      return true;
    }
    return false;
  }

  void _pickWidth() async {
    final double? val = await showDialog<double>(
      context: context,
      builder: (BuildContext ctx) {
        double temp = strokeWidth;
        return AlertDialog(
          title: const Text('Épaisseur du trait'),
          content: StatefulBuilder(
            builder:
                (_, void Function(void Function()) setS) =>
                    Slider(
              min: 1,
              max: 16,
              value: temp,
              label: temp.toStringAsFixed(0),
              onChanged: (double v) => setS(() => temp = v),
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Annuler'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, temp),
              child: const Text('OK'),
            ),
          ],
        );
      },
    );
    if (val != null) setState(() => strokeWidth = val);
  }

  void _pickColor() async {
    final List<Color> colors = <Color>[
      Colors.black,
      Colors.grey.shade800,
      Colors.red,
      Colors.orange,
      Colors.amber,
      Colors.green,
      Colors.teal,
      Colors.blue,
      Colors.indigo,
      Colors.purple,
      Colors.brown,
    ];
    final Color? c = await showDialog<Color>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('Couleur'),
        content: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            for (final Color col in colors)
              GestureDetector(
                onTap: () => Navigator.pop(ctx, col),
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: col,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.black26),
                  ),
                ),
              ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
    if (c != null) setState(() => strokeColor = c);
  }

  /// Export complet du dessin en PDF et partage via EmailService
  Future<void> _exportPdfAndShare() async {
    try {
      final Uint8List? png = await controller.exportPngBytes();
      if (png == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Aucun dessin à exporter.')),
          );
        }
        return;
      }

      final pw.Document pdf = pw.Document();
      final pw.ImageProvider image = pw.MemoryImage(png);

      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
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
        '${dir.path}/dessin_${DateTime.now().millisecondsSinceEpoch}.pdf',
      );
      await file.writeAsBytes(await pdf.save());

      if (!mounted) return;

      await EmailService.instance.sendEmail(
        context: context,
        to: '',
        subject: 'Dessin',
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
    final Color bg = Theme.of(context).colorScheme.surface;
    return WillPopScope(
      onWillPop: _confirmLeaveIfDirty,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Dessiner'),
          actions: <Widget>[
            IconButton(
              tooltip: 'Quadrillage',
              icon: Icon(showGrid ? Icons.grid_on : Icons.grid_off),
              onPressed: () => setState(() => showGrid = !showGrid),
            ),
            IconButton(
              tooltip: 'Annuler',
              icon: const Icon(Icons.undo),
              onPressed: controller.canUndo
                  ? () {
                      controller.undo();
                      setState(() => _dirty = true);
                    }
                  : null,
            ),
            IconButton(
              tooltip: 'Effacer',
              icon: const Icon(Icons.delete_outline),
              onPressed: () {
                controller.clear();
                setState(() => _dirty = true);
              },
            ),
            IconButton(
              tooltip: 'Exporter en PDF',
              icon: const Icon(Icons.picture_as_pdf),
              onPressed: _exportPdfAndShare,
            ),
            IconButton(
              tooltip: 'Enregistrer',
              icon: const Icon(Icons.save_alt),
              onPressed: _saveAndClose,
            ),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: LayoutBuilder(
              builder:
                  (BuildContext context, BoxConstraints constraints) {
                // Largeur logique fixe (paysage) + scroll horizontal
                const double canvasWidth = 2000;
                final double height = constraints.maxHeight;

                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: canvasWidth,
                    height: height,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        color: Colors.white,
                        child: DrawingCanvas(
                          controller: controller,
                          showGrid: showGrid,
                          gridSize: 24,
                          strokeColor: strokeColor,
                          strokeWidth: strokeWidth,
                          backgroundColor: Colors.white,
                          onChanged: () =>
                              setState(() => _dirty = true),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        bottomNavigationBar: SafeArea(
          child: Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            color: bg,
            child: Row(
              children: <Widget>[
                Text('Trait: ${strokeWidth.toStringAsFixed(0)}'),
                IconButton(
                  onPressed: _pickWidth,
                  icon: const Icon(Icons.tune),
                ),
                const SizedBox(width: 8),
                const Text('Couleur:'),
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: _pickColor,
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: strokeColor,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.black26),
                    ),
                  ),
                ),
                const Spacer(),
                FilledButton.icon(
                  onPressed: _saveAndClose,
                  icon: const Icon(Icons.save),
                  label: const Text('Enregistrer'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
