import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/firestore_service.dart';

/// Écran de personnalisation des couleurs
/// - Mode global: toutes les clés (1..10 + fonctions)
/// - Mode focus  : une seule clé (ex: 'bloc_note_archives' ou '1'..'10')
class ColorsCustomizationScreen extends StatefulWidget {
  final String? focusKey;
  final Color? currentColor;

  const ColorsCustomizationScreen({
    Key? key,
    this.focusKey,
    this.currentColor,
  }) : super(key: key);

  @override
  State<ColorsCustomizationScreen> createState() =>
      _ColorsCustomizationScreenState();
}

class _ColorsCustomizationScreenState
    extends State<ColorsCustomizationScreen> {
  // Labels affichés. Les pages 1..10 seront remplacées par ceux de Firestore.
  final Map<String, String> _labels = {
    // Fonctions
    'agenda': 'Agenda',
    'priorities': 'Priorités',
    'tasks': 'Tâches',
    'bloc_note': 'Bloc-note',
    'bloc_note_archives': 'Archives blocnote',
    'archives': 'Archives',
    'trash': 'Corbeille',
    'search': 'Recherche',
    'home_background': 'Fond d’écran (Accueil)',
  };

  // Couleurs chargées / sauvegardées
  final Map<String, Color> _colors = {};

  // Liste finale des clés à afficher
  late List<String> _keysToShow;

  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    if (widget.focusKey != null) {
      // Mode focalisé (une seule entrée)
      _keysToShow = [widget.focusKey!];

      // Charger label Firestore si c'est 1..10
      if (RegExp(r'^(?:[1-9]|10)$').hasMatch(widget.focusKey!)) {
        await _loadPageLabelsFromFirestore();
      }

      if (widget.currentColor != null) {
        _colors[widget.focusKey!] = widget.currentColor!;
      } else {
        await _loadOneColor(widget.focusKey!);
      }

      setState(() => _loading = false);
      return;
    }

    // Mode global
    _keysToShow = [
      // Pages 1..10 (labels Firestore)
      '1',
      '2',
      '3',
      '4',
      '5',
      '6',
      '7',
      '8',
      '9',
      '10',
      // Fonctions
      'agenda',
      'priorities',
      'tasks',
      'bloc_note',
      'bloc_note_archives',
      'archives',
      'search',
      'trash',
      'home_background',
    ];

    await _loadPageLabelsFromFirestore(); // remplace 1..10 par labels
    await _loadAllColors();

    setState(() => _loading = false);
  }

  Future<void> _loadPageLabelsFromFirestore() async {
    try {
      final pages = await FirestoreService().fixedPages1to10WithLabels();
      for (final p in pages) {
        final id = p['id'] ?? '';
        final lbl = (p['label'] ?? '').trim();
        if (id.isNotEmpty && lbl.isNotEmpty) {
          _labels[id] = lbl;
        } else if (id.isNotEmpty) {
          _labels[id] = 'Page $id';
        }
      }
    } catch (_) {
      // Fallback : si pas réseau / autre
      for (int i = 1; i <= 10; i++) {
        _labels.putIfAbsent('$i', () => 'Page $i');
      }
    }
  }

  Future<void> _loadAllColors() async {
    final prefs = await SharedPreferences.getInstance();
    for (final k in _keysToShow) {
      final s =
          prefs.getString('color_$k') ?? prefs.getString('color_${k.toLowerCase()}');
      if (s != null) {
        try {
          _colors[k] = Color(int.parse(s));
        } catch (_) {}
      }
    }

    // Defaults raisonnables (si non présents)
    _colors.putIfAbsent('1', () => Colors.orange);
    _colors.putIfAbsent('2', () => Colors.red);
    _colors.putIfAbsent('3', () => Colors.green);
    _colors.putIfAbsent('4', () => Colors.blue);
    _colors.putIfAbsent('5', () => Colors.teal);
    _colors.putIfAbsent('6', () => Colors.indigo);
    _colors.putIfAbsent('7', () => Colors.purple);
    _colors.putIfAbsent('8', () => Colors.cyan);
    _colors.putIfAbsent('9', () => Colors.lime);
    _colors.putIfAbsent('10', () => Colors.deepOrange);

    _colors.putIfAbsent('agenda', () => Colors.purple);
    _colors.putIfAbsent('priorities', () => Colors.purple);
    _colors.putIfAbsent('tasks', () => Colors.green);
    _colors.putIfAbsent('bloc_note', () => Colors.pinkAccent);
    _colors.putIfAbsent('bloc_note_archives', () => Colors.pinkAccent);
    _colors.putIfAbsent('archives', () => Colors.teal);
    _colors.putIfAbsent('search', () => Colors.indigo);
    _colors.putIfAbsent('trash', () => Colors.teal);
    _colors.putIfAbsent('home_background', () => const Color(0xFF0D47A1));
  }

  Future<void> _loadOneColor(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final s = prefs.getString('color_$key') ??
        prefs.getString('color_${key.toLowerCase()}');
    if (s != null) {
      try {
        _colors[key] = Color(int.parse(s));
      } catch (_) {}
    } else {
      // Valeur de base
      if (RegExp(r'^(?:[1-9]|10)$').hasMatch(key)) {
        _colors[key] = Colors.blueGrey;
      } else if (key == 'home_background') {
        _colors[key] = const Color(0xFF0D47A1);
      } else {
        _colors[key] = Colors.teal;
      }
    }
  }

  Future<void> _pickColorFor(String key) async {
    final initial = _colors[key] ?? Colors.blueGrey;
    final newColor = await showDialog<Color?>(
      context: context,
      builder: (_) =>
          _ColorPickerDialog(initialColor: initial, title: _labels[key] ?? key),
    );
    if (newColor == null) return;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('color_$key', newColor.value.toString());

    setState(() => _colors[key] = newColor);

    // En mode focus, retourner "true" pour forcer un refresh de l'appelant
    if (widget.focusKey != null && context.mounted) {
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.focusKey == null
        ? 'Personnaliser les couleurs'
        : 'Couleur — ${_labels[widget.focusKey!] ?? widget.focusKey}';

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (widget.focusKey == null)
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Recharger les labels',
              onPressed: () async {
                setState(() => _loading = true);
                await _loadPageLabelsFromFirestore();
                setState(() => _loading = false);
              },
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : (widget.focusKey != null)
              ? _buildSingleListTile(widget.focusKey!)
              : _buildClassicList(),
    );
  }

  /// Mise en page "classique" en LISTE, sections claires.
  Widget _buildClassicList() {
    final pageKeys = _keysToShow
        .where((k) => RegExp(r'^(?:[1-9]|10)$').hasMatch(k))
        .toList();
    final funcKeys =
        _keysToShow.where((k) => !pageKeys.contains(k)).toList();

    return ListView(
      children: [
        const _SectionHeader('Pages 1–10'),
        ...pageKeys.map(_buildSingleListTile),
        const _SectionHeader('Fonctions'),
        ...funcKeys.map(_buildSingleListTile),
      ],
    );
  }

  /// Une ligne : pastille, label (avec label Firestore pour 1..10), chevron.
  Widget _buildSingleListTile(String key) {
    final label = _labels[key] ??
        (RegExp(r'^(?:[1-9]|10)$').hasMatch(key) ? 'Page $key' : key);
    final color = _colors[key] ?? Colors.blueGrey;

    return ListTile(
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      leading: _ColorDot(color: color),
      title: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _pickColorFor(key),
    );
  }
}

/// Petit entête de section
class _SectionHeader extends StatelessWidget {
  final String text;
  const _SectionHeader(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleMedium!.copyWith(
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.primary,
            ),
      ),
    );
  }
}

/// Pastille ronde de couleur
class _ColorDot extends StatelessWidget {
  final Color color;
  const _ColorDot({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.15),
            blurRadius: 4,
            offset: const Offset(0, 1),
          )
        ],
        border: Border.all(color: Colors.black12),
      ),
    );
  }
}

/// Sélecteur simple sans package externe
class _ColorPickerDialog extends StatefulWidget {
  final Color initialColor;
  final String title;
  const _ColorPickerDialog(
      {required this.initialColor, required this.title});

  @override
  State<_ColorPickerDialog> createState() => _ColorPickerDialogState();
}

class _ColorPickerDialogState extends State<_ColorPickerDialog> {
  late Color _current;

  static final List<Color> _presets = <Color>[
    Colors.red,
    Colors.pink,
    Colors.purple,
    Colors.deepPurple,
    Colors.indigo,
    Colors.blue,
    Colors.lightBlue,
    Colors.cyan,
    Colors.teal,
    Colors.green,
    Colors.lightGreen,
    Colors.lime,
    Colors.yellow,
    Colors.amber,
    Colors.orange,
    Colors.deepOrange,
    Colors.brown,
    Colors.blueGrey,
    Colors.grey,
    Colors.black,
  ];

  @override
  void initState() {
    super.initState();
    _current = widget.initialColor;
  }

  void _tint(double factor) {
    HSLColor hsl = HSLColor.fromColor(_current);
    final l = (hsl.lightness * factor).clamp(0.05, 0.95);
    setState(() => _current = hsl.withLightness(l).toColor());
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Choisir une couleur — ${widget.title}'),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 48,
              decoration: BoxDecoration(
                color: _current,
                borderRadius: BorderRadius.circular(8),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.2),
                    blurRadius: 6,
                  )
                ],
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _presets.map((c) {
                return InkWell(
                  onTap: () => setState(() => _current = c),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: c,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.black26),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.light_mode, size: 18),
                  label: const Text('Plus clair'),
                  onPressed: () => _tint(1.15),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.dark_mode, size: 18),
                  label: const Text('Plus foncé'),
                  onPressed: () => _tint(0.85),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, null),
          child: const Text('Annuler'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, _current),
          child: const Text('OK'),
        ),
      ],
    );
  }
}
