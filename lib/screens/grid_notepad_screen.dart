// lib/screens/grid_notepad_screen.dart
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../widgets/na_app_bar.dart';

import '../services/email_service.dart';
import 'draw_screen.dart';

class GridNotepadScreen extends StatefulWidget {
  final DocumentReference<Map<String, dynamic>> docRef;
  final Color baseColor;
  const GridNotepadScreen({
    super.key,
    required this.docRef,
    required this.baseColor,
  });

  @override
  State<GridNotepadScreen> createState() => _GridNotepadScreenState();
}

class _GridNotepadScreenState extends State<GridNotepadScreen> {
  final TextEditingController _textCtrl = TextEditingController();

  int _gridSize = 32;
  String _fontFamily = '';
  String _inkStyle = 'Bic (noir)';
  bool _loading = true;

  /// "text" (par défaut) ou "drawing"
  String _mode = 'text';

  /// Chemin du PNG plein écran quand mode = "drawing"
  String? _drawingPath;

  /// Affichage ou non du quadrillage
  bool _showGrid = true;

  /// Clé pour capturer TOUTE la page de quadrillage (texte) en image
  final GlobalKey _pageKey = GlobalKey();

  static const List<String> _fontOptions = <String>[
    '',
    'monospace',
    'serif',
    'sans-serif',
    'RobotoMono',
    'PatrickHand',
    'Caveat',
    'ShadowsIntoLight',
    'HomemadeApple',
    'IndieFlower',
  ];

  static const List<String> _inkOptions = <String>[
    'Bic (noir)',
    'Stylo gel',
    'Feutre fin',
    'Crayon gris',
  ];

  double _baselineFactor(String family) {
    switch (family) {
      case 'PatrickHand':
      case 'Caveat':
      case 'ShadowsIntoLight':
      case 'HomemadeApple':
      case 'IndieFlower':
        return 0.82;
      case 'monospace':
      case 'RobotoMono':
        return 0.80;
      case 'serif':
        return 0.78;
      default:
        return 0.80;
    }
  }

  double _fontSizeForGrid(int cell) {
    if (_fontFamily == 'Caveat' ||
        _fontFamily == 'ShadowsIntoLight' ||
        _fontFamily == 'IndieFlower') {
      return cell * 0.60;
    }
    if (_fontFamily == 'PatrickHand' || _fontFamily == 'HomemadeApple') {
      return cell * 0.62;
    }
    return cell * 0.62;
  }

  double _topSnapPadding(int cell) {
    final double fs = _fontSizeForGrid(cell);
    final double baseline = fs * _baselineFactor(_fontFamily);
    final double mod = baseline % cell;
    final double add = (cell - mod) % cell;
    return add;
  }

  TextStyle _inkTextStyleBase(double fs, double lineMultiple) {
    Color color;
    FontWeight weight = FontWeight.w500;
    switch (_inkStyle) {
      case 'Stylo gel':
        color = Colors.black.withOpacity(0.92);
        weight = FontWeight.w600;
        break;
      case 'Feutre fin':
        color = const Color(0xFF111111).withOpacity(0.88);
        weight = FontWeight.w600;
        break;
      case 'Crayon gris':
        color = const Color(0xFF4A4A4A).withOpacity(0.85);
        weight = FontWeight.w400;
        break;
      case 'Bic (noir)':
      default:
        color = const Color(0xFF101010).withOpacity(0.9);
        weight = FontWeight.w500;
        break;
    }

    return TextStyle(
      fontFamily: _fontFamily.isEmpty ? null : _fontFamily,
      fontSize: fs,
      height: lineMultiple,
      fontWeight: weight,
      color: color,
    );
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final DocumentSnapshot<Map<String, dynamic>> snap =
        await widget.docRef.get();
    final Map<String, dynamic> data = snap.data() ?? <String, dynamic>{};
    _textCtrl.text = (data['content'] ?? '') as String;
    _gridSize = (data['gridSize'] ?? _gridSize) as int;
    _fontFamily = (data['fontFamily'] ?? '') as String;
    _inkStyle = (data['inkStyle'] ?? _inkStyle) as String;
    _mode = (data['mode'] ?? 'text') as String;
    _drawingPath = (data['drawingPath'] as String?)?.trim();

    final dynamic sg = data['showGrid'];
    if (sg is bool) {
      _showGrid = sg;
    } else {
      _showGrid = true;
    }

    setState(() => _loading = false);
  }

  Future<void> _save() async {
    await widget.docRef.set(
      <String, dynamic>{
        'type': 'grid',
        'content': _textCtrl.text,
        'gridSize': _gridSize,
        'fontFamily': _fontFamily,
        'inkStyle': _inkStyle,
        'mode': _mode,
        'showGrid': _showGrid,
        if (_drawingPath != null) 'drawingPath': _drawingPath,
      },
      SetOptions(merge: true),
    );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Quadrillage enregistré')),
      );
    }
  }

  Future<void> _attachDrawingAsMain(String path) async {
    _mode = 'drawing';
    _drawingPath = path;

    await widget.docRef.set(
      <String, dynamic>{
        'type': 'grid',
        'mode': 'drawing',
        'drawingPath': path,
      },
      SetOptions(merge: true),
    );

    setState(() {});
  }

  void _openSettings() {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const ListTile(
                title: Text(
                  'Paramètres du quadrillage',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Taille du quadrillage',
                    style: TextStyle(fontSize: 13, color: Colors.black54),
                  ),
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  _SizeChip(
                    label: 'Petit',
                    value: 16,
                    current: _gridSize,
                    onSelected: (int v) => setState(() => _gridSize = v),
                  ),
                  _SizeChip(
                    label: 'Moyen',
                    value: 24,
                    current: _gridSize,
                    onSelected: (int v) => setState(() => _gridSize = v),
                  ),
                  _SizeChip(
                    label: 'Grand',
                    value: 32,
                    current: _gridSize,
                    onSelected: (int v) => setState(() => _gridSize = v),
                  ),
                  _SizeChip(
                    label: 'Très grand',
                    value: 40,
                    current: _gridSize,
                    onSelected: (int v) => setState(() => _gridSize = v),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Police d’écriture',
                    style: TextStyle(fontSize: 13, color: Colors.black54),
                  ),
                ),
              ),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  value: _fontOptions.contains(_fontFamily) ? _fontFamily : '',
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                  ),
                  items: _fontOptions
                      .map(
                        (String f) => DropdownMenuItem<String>(
                          value: f,
                          child: Text(f.isEmpty ? 'Défaut système' : f),
                        ),
                      )
                      .toList(),
                  onChanged: (String? v) =>
                      setState(() => _fontFamily = v ?? ''),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Type d’encre',
                    style: TextStyle(fontSize: 13, color: Colors.black54),
                  ),
                ),
              ),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  value: _inkOptions.contains(_inkStyle)
                      ? _inkStyle
                      : _inkOptions.first,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                  ),
                  items: _inkOptions
                      .map(
                        (String e) => DropdownMenuItem<String>(
                          value: e,
                          child: Text(e),
                        ),
                      )
                      .toList(),
                  onChanged: (String? v) =>
                      setState(() => _inkStyle = v ?? _inkStyle),
                ),
              ),
              const SizedBox(height: 8),
              if (_mode == 'drawing')
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () async {
                        _mode = 'text';
                        await widget.docRef.set(
                          <String, dynamic>{'mode': 'text'},
                          SetOptions(merge: true),
                        );
                        if (mounted) setState(() {});
                      },
                      icon: const Icon(Icons.text_fields),
                      label: const Text('Revenir au texte'),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------- Capture du quadrillage texte pour le PDF ----------

  Future<Uint8List?> _captureTextGridAsPng() async {
    final RenderRepaintBoundary? boundary =
        _pageKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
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

  /// Export complet en PDF (texte ou dessin) puis envoi via EmailService
  Future<void> _exportToPdfAndSend() async {
    try {
      final pw.Document pdf = pw.Document();

      if (_mode == 'drawing' &&
          _drawingPath != null &&
          File(_drawingPath!).existsSync()) {
        // PDF avec l’image PNG complète du dessin
        final File imgFile = File(_drawingPath!);
        final Uint8List bytes = await imgFile.readAsBytes();
        final pw.ImageProvider image = pw.MemoryImage(bytes);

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
      } else if (_mode == 'text') {
        // Capture TOUTE la page de quadrillage (largeur 2000) en image
        final Uint8List? pngBytes = await _captureTextGridAsPng();
        if (pngBytes != null) {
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
        } else {
          // Fallback texte simple
          pdf.addPage(
            pw.MultiPage(
              pageFormat: PdfPageFormat.a4,
              margin: const pw.EdgeInsets.all(24),
              build: (pw.Context ctx) => <pw.Widget>[
                pw.Text(
                  'Quadrillage',
                  style: pw.TextStyle(
                    fontSize: 18,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 12),
                pw.Text(_textCtrl.text),
              ],
            ),
          );
        }
      } else {
        pdf.addPage(
          pw.Page(
            pageFormat: PdfPageFormat.a4,
            build: (pw.Context ctx) =>
                pw.Center(child: pw.Text('Quadrillage vide')),
          ),
        );
      }

      final Directory dir = await getTemporaryDirectory();
      final File file = File(
        '${dir.path}/quadrillage_${DateTime.now().millisecondsSinceEpoch}.pdf',
      );
      await file.writeAsBytes(await pdf.save());

      if (!mounted) return;

      await EmailService.instance.sendEmail(
        context: context,
        to: '',
        subject: 'Quadrillage',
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
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final MediaQueryData mq = MediaQuery.of(context);
    final MediaQueryData fixedMq =
        mq.copyWith(textScaler: const TextScaler.linear(1.0));

    final double fs = _fontSizeForGrid(_gridSize);
    final double lineMultiple = _gridSize / fs;
    final double lineHeightPx = _gridSize.toDouble();

    final Color base = widget.baseColor;

    return MediaQuery(
      data: fixedMq,
      child: Scaffold(
        appBar: NAAppBar(
          title: 'Quadrillage',
          backgroundColor: base,
          foregroundColor: Colors.white,
          actions: <Widget>[
            IconButton(
              tooltip: 'Afficher / masquer le quadrillage',
              icon: Icon(_showGrid ? Icons.grid_on : Icons.grid_off),
              onPressed: () {
                setState(() {
                  _showGrid = !_showGrid;
                });
              },
            ),
            IconButton(
              tooltip: 'Dessiner',
              icon: const Icon(Icons.brush),
              onPressed: () async {
                final dynamic path = await Navigator.of(context).push(
                  MaterialPageRoute<String>(
                    builder: (_) => const DrawScreen(initialGrid: true),
                  ),
                );

                if (!mounted) return;
                if (path is String && path.isNotEmpty) {
                  await _attachDrawingAsMain(path);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content:
                          Text('Dessin enregistré en tant que quadrillage'),
                    ),
                  );
                }
              },
            ),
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
            IconButton(
              tooltip: 'Paramètres',
              icon: const Icon(Icons.settings_outlined),
              onPressed: _openSettings,
            ),
          ],
        ),
        body: _mode == 'drawing'
            ? _buildDrawingFullScreen()
            : _buildTextOnGrid(fs, lineMultiple, lineHeightPx),
      ),
    );
  }

  Widget _buildDrawingFullScreen() {
    final String? path = _drawingPath;
    final bool hasFile =
        path != null && path.isNotEmpty && File(path).existsSync();

    if (!hasFile) {
      return const Center(child: Text('Aucun dessin disponible'));
    }

    return Center(
      child: InteractiveViewer(
        minScale: 1.0,
        maxScale: 4.0,
        child: Image.file(
          File(path!),
          fit: BoxFit.contain,
        ),
      ),
    );
  }

  Widget _buildTextOnGrid(
    double fs,
    double lineMultiple,
    double lineHeightPx,
  ) {
    const double canvasWidth = 2000;

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double height = constraints.maxHeight;

        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: RepaintBoundary(
            key: _pageKey,
            child: SizedBox(
              width: canvasWidth,
              height: height,
              child: Stack(
                children: <Widget>[
                  if (_showGrid)
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _AlignedGridPainter(
                          cell: lineHeightPx,
                          color: Colors.grey.withOpacity(0.35),
                        ),
                      ),
                    ),
                  Positioned.fill(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        12,
                        12 + _topSnapPadding(_gridSize),
                        12,
                        12,
                      ),
                      child: TextField(
                        controller: _textCtrl,
                        keyboardType: TextInputType.multiline,
                        textInputAction: TextInputAction.newline,
                        minLines: null,
                        maxLines: null,
                        expands: true,
                        cursorHeight: fs * 0.95,
                        style: _inkTextStyleBase(fs, lineMultiple),
                        strutStyle: StrutStyle(
                          forceStrutHeight: true,
                          height: lineMultiple,
                          leading: 0,
                          fontSize: fs,
                          fontFamily:
                              _fontFamily.isEmpty ? null : _fontFamily,
                        ),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          hintText: 'Écrire ici…',
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SizeChip extends StatelessWidget {
  final String label;
  final int value;
  final int current;
  final void Function(int) onSelected;
  const _SizeChip({
    required this.label,
    required this.value,
    required this.current,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final bool selected = current == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(value),
    );
  }
}

class _AlignedGridPainter extends CustomPainter {
  final double cell;
  final Color color;
  _AlignedGridPainter({required this.cell, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color
      ..strokeWidth = 1;

    for (double x = 0; x <= size.width; x += cell) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y <= size.height; y += cell) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _AlignedGridPainter old) =>
      old.cell != cell || old.color != color;
}
