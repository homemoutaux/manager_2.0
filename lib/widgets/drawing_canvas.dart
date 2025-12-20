// lib/widgets/drawing_canvas.dart
import 'dart:ui' as ui;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart'; // nécessaire pour RenderRepaintBoundary

class DrawingCanvasController {
  _DrawingCanvasState? _state;
  void _bind(_DrawingCanvasState s) => _state = s;

  bool get canUndo => (_state?._paths.isNotEmpty ?? false);

  void undo() => _state?.undo();
  void clear() => _state?.clear();

  /// Exporte une image PNG des contenus (quadrillage inclus s'il est actif).
  /// Garanti un Future<Uint8List?> (jamais Future?).
  Future<Uint8List?> exportPngBytes() {
    final s = _state;
    if (s == null) return Future<Uint8List?>.value(null);
    return s.exportPngBytes();
  }
}

class DrawingCanvas extends StatefulWidget {
  final DrawingCanvasController? controller;

  /// Affiche un quadrillage par dessus la zone de dessin.
  final bool showGrid;

  /// Pas du quadrillage en pixels.
  final double gridSize;

  /// Couleur du trait.
  final Color strokeColor;

  /// Épaisseur du trait.
  final double strokeWidth;

  /// Couleur de fond du canvas exporté (utile si on veut autre chose que transparent).
  final Color? backgroundColor;

  /// Notifie l'écran parent si l'utilisateur a modifié quelque chose (start/undo/clear).
  final VoidCallback? onChanged;

  const DrawingCanvas({
    super.key,
    this.controller,
    this.showGrid = false,
    this.gridSize = 24,
    this.strokeColor = Colors.black,
    this.strokeWidth = 3.0,
    this.backgroundColor,
    this.onChanged,
  });

  @override
  State<DrawingCanvas> createState() => _DrawingCanvasState();
}

class _DrawingCanvasState extends State<DrawingCanvas> {
  final _repaintKey = GlobalKey();
  final _paths = <_Stroke>[];
  _Stroke? _current;

  @override
  void initState() {
    super.initState();
    widget.controller?._bind(this);
  }

  Future<Uint8List?> exportPngBytes() async {
    // Laisse le temps au dernier trait d’être peint.
    await Future.delayed(const Duration(milliseconds: 16));
    final ctx = _repaintKey.currentContext;
    if (ctx == null) return null;

    final renderObj = ctx.findRenderObject();
    if (renderObj is! RenderRepaintBoundary) return null;

    final boundary = renderObj as RenderRepaintBoundary;

    // Si encore besoin de peindre, attends une frame.
    if (boundary.debugNeedsPaint) {
      await Future.delayed(const Duration(milliseconds: 16));
    }

    final ui.Image img = await boundary.toImage(pixelRatio: 3.0);
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    return byteData?.buffer.asUint8List();
  }

  void _start(Offset pos) {
    setState(() {
      _current = _Stroke(
        color: widget.strokeColor,
        width: widget.strokeWidth,
        points: [pos],
      );
      _paths.add(_current!);
    });
    widget.onChanged?.call();
  }

  void _update(Offset pos) {
    setState(() => _current?.points.add(pos));
  }

  void _end() {
    setState(() => _current = null);
  }

  void undo() {
    if (_paths.isNotEmpty) {
      setState(() => _paths.removeLast());
      widget.onChanged?.call();
    }
  }

  void clear() {
    setState(() => _paths.clear());
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      key: _repaintKey,
      child: LayoutBuilder(
        builder: (context, constraints) {
          return GestureDetector(
            onPanStart: (d) => _start(d.localPosition),
            onPanUpdate: (d) => _update(d.localPosition),
            onPanEnd: (_) => _end(),
            child: CustomPaint(
              painter: _CanvasPainter(
                strokes: _paths,
                showGrid: widget.showGrid,
                gridSize: widget.gridSize,
                background: widget.backgroundColor,
              ),
              size: Size.infinite,
            ),
          );
        },
      ),
    );
  }
}

class _Stroke {
  _Stroke({required this.color, required this.width, required this.points});
  final Color color;
  final double width;
  final List<Offset> points;
}

class _CanvasPainter extends CustomPainter {
  _CanvasPainter({
    required this.strokes,
    required this.showGrid,
    required this.gridSize,
    required this.background,
  });

  final List<_Stroke> strokes;
  final bool showGrid;
  final double gridSize;
  final Color? background;

  @override
  void paint(Canvas canvas, Size size) {
    // Fond optionnel
    if (background != null) {
      final bg = Paint()..color = background!;
      canvas.drawRect(Offset.zero & size, bg);
    }

    // Quadrillage (optionnel)
    if (showGrid) {
      final gridPaint = Paint()
        ..color = Colors.grey.withOpacity(0.25)
        ..strokeWidth = 1;
      for (double x = 0; x <= size.width; x += gridSize) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
      }
      for (double y = 0; y <= size.height; y += gridSize) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
      }
    }

    // Traits
    for (final s in strokes) {
      final p = Paint()
        ..color = s.color
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = s.width;
      final path = Path();
      if (s.points.isNotEmpty) {
        path.moveTo(s.points.first.dx, s.points.first.dy);
        for (int i = 1; i < s.points.length; i++) {
          path.lineTo(s.points[i].dx, s.points[i].dy);
        }
        canvas.drawPath(path, p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CanvasPainter old) {
    return old.strokes != strokes ||
        old.showGrid != showGrid ||
        old.gridSize != gridSize ||
        old.background != background;
  }
}
