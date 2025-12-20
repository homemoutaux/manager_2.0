// lib/screens/home_screen.dart
import 'dart:math' as math;
import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

// Import conditionnel: web => fullscreen_web.dart, sinon => fullscreen_stub.dart
import '../utils/fullscreen_stub.dart'
    if (dart.library.html) '../utils/fullscreen_web.dart' as webfs;

import '../widgets/round_button_grid.dart';
import '../services/biometric_helper.dart';
import '../services/security_settings_service.dart';
import '../services/firestore_service.dart';
import '../services/local_backup_service.dart'; // ✅ sauvegarde locale
import '../services/home_visibility_service.dart';

import '../providers/layout_mode_provider.dart';

import 'settings_screen.dart';
import 'bloc_note_unifie_screen.dart';
import 'colors_customization_screen.dart';
import 'global_search_screen.dart';
import 'rubriques_list_page.dart';

enum HomeLayoutMode {
  tiles,
  explorer,
}

class HomeScreen extends StatefulWidget {
  final Color baseColor;
  const HomeScreen({super.key, this.baseColor = const Color(0xFF0D47A1)});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  bool _isFullscreen = false;

  HomeLayoutMode _layoutMode = HomeLayoutMode.tiles;

  // ✅ Service de sauvegarde locale
  final LocalBackupService _backupService = LocalBackupService();

  // Libellés par défaut
  final Map<String, String> _labels = {
    '1': 'page 1',
    '2': 'page 2',
    '3': 'page 3',
    '4': 'page 4',
    '5': 'page 5',
    '6': 'page 6',
    '7': 'page 7',
    '8': 'page 8',
    '9': 'page 9',
    '10': 'page 10',
    'agenda': 'Agenda',
    'priorities': 'Priorités',
    'tasks': 'Tâches',
    'bloc_note': 'Bloc-note',
    'bloc_note_archives': 'Archives blocnote',
    'archives': 'Archives',
    'trash': 'Corbeille',
    'search': 'Recherche',
  };

  // Couleurs paramétrables
  final Map<String, Color> _customColors = {
    '1': Colors.orange,
    '2': Colors.red,
    '3': Colors.green,
    '4': Colors.blue,
    '5': Colors.teal,
    '6': Colors.indigo,
    '7': Colors.purple,
    '8': Colors.cyan,
    '9': Colors.lime,
    '10': Colors.deepOrange,
    'agenda': Colors.purple,
    'priorities': Colors.purple,
    'tasks': Colors.green,
    'bloc_note': Colors.pinkAccent,
    'bloc_note_archives': Colors.pinkAccent,
    'archives': Colors.teal,
    'trash': Colors.teal,
    'search': Colors.indigo,
    'home_background': Color(0xFF0D47A1),
  };


// Toutes les icônes qui peuvent être masquées sur l'écran d'accueil.
// true dans `_hidden` = icône masquée.
final List<String> _allHomeKeys = [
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
  'agenda',
  'bloc_note',
  'tasks',
  'priorities',
  'archives',
  'search',
  'trash',
];

final Map<String, bool> _hidden = {};

  bool get _isDesktop =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.macOS);

  @override
  void initState() {
    super.initState();
    _loadLayoutMode();
    _loadServerLabels();
    _loadCustomLabels();
    _loadCustomColors();
    _probeInitialFullscreen();
    _loadHiddenIcons();

    // ✅ Sauvegarde auto à la première ouverture de la journée
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final path = await _backupService.autoDailyBackupIfNeeded();
        if (!mounted) return;

        if (path != null) {
          // On affiche où la sauvegarde a été enregistrée
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Sauvegarde automatique du jour effectuée.\nFichier : $path',
              ),
              duration: const Duration(seconds: 5),
            ),
          );
        }
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur lors de la sauvegarde automatique : $e'),
          ),
        );
      }
    });
  }

  Future<void> _probeInitialFullscreen() async {
    if (kIsWeb && webfs.WebFullscreen.isSupported) {
      final f = await webfs.WebFullscreen.isFullscreen();
      if (mounted) setState(() => _isFullscreen = f);
    } else if (_isDesktop) {
      try {
        _isFullscreen = await windowManager.isFullScreen();
      } catch (_) {
        // noop
      }
    }
  }

Future<void> _loadHiddenIcons() async {
  final map = await HomeVisibilityService.loadAll(_allHomeKeys);
  if (!mounted) return;
  setState(() {
    _hidden.clear();
    _hidden.addAll(map);
  });
}

bool _isHidden(String key) {
  return _hidden[key] ?? false;
}

/// Retire des grilles les boutons dont la clé est marquée comme masquée.
List<List<Map<String, dynamic>>> _applyVisibility(
  List<List<Map<String, dynamic>>> groups,
) {
  return groups
      .map((row) => row
          .where((btn) => !_isHidden(btn['key'] as String))
          .toList())
      .where((row) => row.isNotEmpty)
      .toList();
}


  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadCustomColors();
  }

  Future<void> _loadServerLabels() async {
    try {
      final pages = await FirestoreService().fixedPages1to10WithLabels();
      if (!mounted) return;
      setState(() {
        for (final p in pages) {
          final id = p['id'] ?? '';
          final lbl = p['label'] ?? '';
          if (id.isNotEmpty && lbl.isNotEmpty) {
            _labels[id] = lbl;
          }
        }
      });
    } catch (_) {}
  }

  Future<void> _loadCustomLabels() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      for (final k in _labels.keys) {
        final v = prefs.getString('label_$k');
        if (v != null && v.isNotEmpty) _labels[k] = v;
      }
    });
  }

  Future<void> _loadCustomColors() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      for (final k in _customColors.keys) {
        final s =
            prefs.getString('color_$k') ?? prefs.getString('color_${k.toLowerCase()}');
        if (s != null) {
          try {
            _customColors[k] = Color(int.parse(s));
          } catch (_) {}
        }
      }
    });
  }

  Future<void> _loadLayoutMode() async {
    final prefs = await SharedPreferences.getInstance();
    final index = prefs.getInt('homeLayoutMode') ?? 0;
    if (index >= 0 && index < HomeLayoutMode.values.length) {
      setState(() {
        _layoutMode = HomeLayoutMode.values[index];
      });
    }
  }

  Future<void> _saveLayoutMode() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('homeLayoutMode', _layoutMode.index);
  }

  void _toggleLayoutMode() {
    setState(() {
      _layoutMode = _layoutMode == HomeLayoutMode.tiles
          ? HomeLayoutMode.explorer
          : HomeLayoutMode.tiles;
    });
    // Persiste + notifie toute l'app (Provider)
    context.read<LayoutModeProvider>().setModeIndex(_layoutMode.index);
    _saveLayoutMode();
  }

  Future<void> _editLabel(String key) async {
    final controller = TextEditingController(text: _labels[key] ?? key);
    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Renommer la section'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () async {
              final t = controller.text.trim();
              if (t.isNotEmpty) {
                final prefs = await SharedPreferences.getInstance();
                await prefs.setString('label_$key', t);
                setState(() => _labels[key] = t);
                if (RegExp(r'^(?:[1-9]|10)$').hasMatch(key)) {
                  try {
                    await FirestoreService().updateLabel(key, t);
                  } catch (_) {}
                }
              }
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Sauvegarder'),
          ),
        ],
      ),
    );
  }

  // ====== MENU "+" PAGE D’ACCUEIL ======
  void _showRootPlusMenu() {
    String? selectedKey;
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) {
        return StatefulBuilder(
          builder: (context, setState) {
            return SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Choisir un dossier (1–10)',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: List.generate(10, (i) => (i + 1).toString()).map((k) {
                        final sel = selectedKey == k;
                        return ChoiceChip(
                          label: Text(_labels[k] ?? 'Dossier $k'),
                          selected: sel,
                          onSelected: (_) => setState(() => selectedKey = k),
                        );
                      }).toList(),
                    ),
                    const Divider(height: 24),
                    if (selectedKey == null)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 8.0),
                        child: Text(
                          'Sélectionne d\'abord un dossier.',
                          style: TextStyle(fontStyle: FontStyle.italic),
                        ),
                      ),
                    if (selectedKey != null) ...[
                      ListTile(
                        leading: const Icon(Icons.create_new_folder_rounded),
                        title: const Text('Créer un dossier'),
                        onTap: () async {
                          final controller = TextEditingController();
                          await showDialog(
                            context: context,
                            builder: (_) => AlertDialog(
                              title: const Text('Nouvelle rubrique'),
                              content: TextField(
                                controller: controller,
                                decoration: const InputDecoration(
                                  hintText: 'Titre de la rubrique',
                                  border: OutlineInputBorder(),
                                ),
                                autofocus: true,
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
                                      await FirestoreService()
                                          .addRubrique(selectedKey!, title);
                                    }
                                    if (context.mounted) {
                                      Navigator.pop(context);
                                    }
                                  },
                                  child: const Text('Créer'),
                                ),
                              ],
                            ),
                          );
                          if (context.mounted) Navigator.pop(context);
                        },
                      ),
                      for (final entry in [
                        ('Ajouter du texte libre', Icons.text_snippet_rounded),
                        ('Quadrillage', Icons.grid_on_rounded),
                        ('PDCA', Icons.stacked_bar_chart_rounded),
                        ('RH', Icons.badge_rounded),
                        ('HSE', Icons.health_and_safety_rounded),
                        ('Audits aux postes', Icons.assignment_turned_in_rounded),
                      ])
                        ListTile(
                          leading: Icon(entry.$2),
                          title: Text(entry.$1),
                          subtitle: const Text(
                            'Ouvre le dossier choisi pour ajouter le contenu',
                          ),
                          onTap: () {
                            Navigator.pop(context);
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => RubriquesListPage(
                                  collectionName: selectedKey!,
                                  title: _labels[selectedKey] ?? selectedKey!,
                                  baseColor: _customColors[selectedKey] ??
                                      Theme.of(context).colorScheme.primary,
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _onTap(String key) async {
    final requiresAuth = await SecuritySettingsService.requiresAuthentication(key);
    if (requiresAuth) {
      final ok = await BiometricHelper.authenticate(
        context: context,
        key: key,
      );
      if (!ok) return;
    }
    if (!mounted) return;

    if (RegExp(r'^(?:[1-9]|10)$').hasMatch(key)) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => RubriquesListPage(
            collectionName: key,
            title: _labels[key] ?? key,
            baseColor: _customColors[key] ?? Theme.of(context).colorScheme.primary,
          ),
        ),
      );
      return;
    }

    switch (key) {
      case 'bloc_note':
      case 'bloc_note_archives':
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => const BlocNoteUnifieScreen(),
          ),
        );
        return;
      case 'search':
        _openSearch();
        return;
      case 'agenda':
      case 'priorities':
      case 'tasks':
      case 'archives':
      case 'trash':
        final routes = {
          'agenda': '/agenda',
          'priorities': '/priorities',
          'tasks': '/tasks',
          'archives': '/archives',
          'trash': '/trash',
        };
        Navigator.pushNamed(context, routes[key]!);
        return;
      default:
        return;
    }
  }

  void _openSearch() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const GlobalSearchScreen(),
      ),
    );
  }

  Future<void> _openSettings() async {
    final needsAuth = await SecuritySettingsService.isSettingsProtected();
    if (needsAuth) {
      bool ok = await BiometricHelper.authenticate(
        context: context,
        key: 'settings',
        alwaysRequireAuth: true,
      );
      if (!ok) {
        ok = await BiometricHelper.authenticate(
          context: context,
          key: 'settings',
          method: 'pin',
          alwaysRequireAuth: true,
        );
      }
      if (!ok) return;
    }
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const SettingsScreen(),
      ),
    );
    // Rechargement de la visibilité des icônes après retour des paramètres
    _loadHiddenIcons();
  }

  Future<void> _openColorCustomization() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const ColorsCustomizationScreen(),
      ),
    );
    _loadCustomColors();
  }

  Color _tileColor(String key) {
    return _customColors[key] ?? const Color(0xFFEDEDED);
  }

  IconData _iconFor(String key) {
    if (RegExp(r'^(?:[1-9]|10)$').hasMatch(key)) return Icons.folder;
    switch (key) {
      case 'agenda':
        return Icons.calendar_today;
      case 'priorities':
        return Icons.star;
      case 'tasks':
        return Icons.check_circle;
      case 'bloc_note':
        return Icons.mic;
      case 'bloc_note_archives':
        return Icons.archive;
      case 'archives':
        return Icons.inventory_2_outlined;
      case 'trash':
        return Icons.delete;
      case 'search':
        return Icons.search;
      default:
        return Icons.folder;
    }
  }

  bool get _showFullscreenAction =>
      kIsWeb ||
      _isDesktop ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  Future<void> _enterFullscreen() async {
    try {
      if (kIsWeb) {
        if (webfs.WebFullscreen.isSupported) {
          await webfs.WebFullscreen.enter();
          setState(() => _isFullscreen = true);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Le plein écran web n’est pas supporté par ce navigateur.',
              ),
            ),
          );
        }
        return;
      }

      if (_isDesktop) {
        await windowManager.setFullScreen(true);
        setState(() => _isFullscreen = true);
        return;
      }

      await SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.immersiveSticky,
      );
      setState(() => _isFullscreen = true);
    } catch (_) {}
  }

  Future<void> _exitFullscreen() async {
    try {
      if (kIsWeb) {
        await webfs.WebFullscreen.exit();
        setState(() => _isFullscreen = false);
        return;
      }

      if (_isDesktop) {
        await windowManager.setFullScreen(false);
        setState(() => _isFullscreen = false);
        return;
      }

      await SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.edgeToEdge,
      );
      setState(() => _isFullscreen = false);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final base = _customColors['home_background'] ?? widget.baseColor;
    final baseLight = base.withOpacity(0.75);

    // Grille pour le mode portrait
    final rawButtonsPortrait = [
      [
        {'key': '1', 'label': _labels['1'], 'icon': _iconFor('1')},
        {'key': '2', 'label': _labels['2'], 'icon': _iconFor('2')},
        {'key': '3', 'label': _labels['3'], 'icon': _iconFor('3')},
      ],
      [
        {'key': '4', 'label': _labels['4'], 'icon': _iconFor('4')},
        {'key': '5', 'label': _labels['5'], 'icon': _iconFor('5')},
        {'key': '6', 'label': _labels['6'], 'icon': _iconFor('6')},
      ],
      [
        {'key': '7', 'label': _labels['7'], 'icon': _iconFor('7')},
        {'key': '8', 'label': _labels['8'], 'icon': _iconFor('8')},
        {'key': '9', 'label': _labels['9'], 'icon': _iconFor('9')},
      ],
      [
        {'key': '10', 'label': _labels['10'], 'icon': _iconFor('10')},
        {'key': 'agenda', 'label': _labels['agenda'], 'icon': _iconFor('agenda')},
      ],
      [
        {
          'key': 'bloc_note',
          'label': _labels['bloc_note'],
          'icon': _iconFor('bloc_note')
        },
        {
          'key': 'tasks',
          'label': _labels['tasks'],
          'icon': _iconFor('tasks')
        },
        {
          'key': 'priorities',
          'label': _labels['priorities'],
          'icon': _iconFor('priorities')
        },
      ],
      [
        {
          'key': 'archives',
          'label': _labels['archives'],
          'icon': _iconFor('archives')
        },
        {
          'key': 'search',
          'label': _labels['search'],
          'icon': _iconFor('search')
        },
        {
          'key': 'trash',
          'label': _labels['trash'],
          'icon': _iconFor('trash')
        },
      ],
    ];

    // Grille pour le mode paysage (3 x 6)
    final buttonsPortrait = _applyVisibility(rawButtonsPortrait);
    final buttonsLandscape = _applyVisibility(_landscapeButtons3x6Ordered());

    return LayoutBuilder(
      builder: (context, constraints) {
        final screenW =
            constraints.maxWidth.isFinite ? constraints.maxWidth : MediaQuery.sizeOf(context).width;
        final screenH =
            constraints.maxHeight.isFinite ? constraints.maxHeight : MediaQuery.sizeOf(context).height;

        // 🔁 Web + Desktop : paysage dès que la fenêtre est plus large que haute
        // Mobile : on garde ton seuil 1.1
        final bool isLandscape = (_isDesktop || kIsWeb)
            ? screenW >= screenH
            : screenW > screenH * 1.1;

        final shortest = math.min(screenW, screenH);
        final scale = (shortest / 400.0).clamp(0.75, 1.20);
        final double baseMargin = (16.0 * scale).clamp(12.0, 28.0);

        double? fixedPortraitSize;
        if (!isLandscape) {
          final availW = screenW - 2 * baseMargin;
          final gap = (baseMargin / 2).clamp(8.0, 16.0);
          final tileByWidth = (availW - 2 * gap) / 3;
          fixedPortraitSize = tileByWidth.clamp(76.0, 140.0);
        }

        double? fixedLandscapeSize;
        if (isLandscape) {
          const rows = 3;
          const cols = 6;
          final availW = screenW - 2 * baseMargin;
          final availH = screenH - 2 * baseMargin - kToolbarHeight;

          final shortestInner = math.min(availW, availH);
          final baseScale = (shortestInner / 400.0).clamp(0.70, 1.30);
          final gap = (16.0 * baseScale).clamp(10.0, 24.0);

          final tileByWidth = (availW - (cols - 1) * gap) / cols;
          final tileByHeight = (availH - (rows - 1) * gap) / rows;

          fixedLandscapeSize =
              math.min(tileByWidth, tileByHeight).clamp(64.0, 260.0);
        }

        return Scaffold(
          appBar: AppBar(
            backgroundColor: Colors.black.withOpacity(0.5),
            elevation: 0,
            centerTitle: false,
            leadingWidth: 120,
            leading: Row(
              children: [
                IconButton(
                  icon: const Icon(
                    Icons.color_lens,
                    color: Colors.white70,
                  ),
                  tooltip: 'Personnaliser les couleurs',
                  onPressed: _openColorCustomization,
                ),
                IconButton(
                  tooltip: _layoutMode == HomeLayoutMode.tiles
                      ? 'Vue type Explorateur Windows'
                      : 'Vue tuiles colorées',
                  icon: Icon(
                    _layoutMode == HomeLayoutMode.tiles
                        ? Icons.folder_open
                        : Icons.dashboard_customize_rounded,
                    color: Colors.white70,
                  ),
                  onPressed: _toggleLayoutMode,
                ),
              ],
            ),
            title: const Text(
              'Manager 2.0',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 24,
                color: Colors.white,
                shadows: [
                  Shadow(
                    color: Colors.black54,
                    offset: Offset(1, 1),
                    blurRadius: 3,
                  )
                ],
              ),
            ),
            actions: [
              IconButton(
                icon: const Icon(
                  Icons.settings,
                  color: Colors.white70,
                ),
                tooltip: 'Paramètres',
                onPressed: _openSettings,
              ),
              if (_showFullscreenAction)
                IconButton(
                  tooltip:
                      _isFullscreen ? 'Quitter le plein écran' : 'Plein écran',
                  icon: Icon(
                    _isFullscreen ? Icons.fullscreen_exit : Icons.fullscreen,
                    color: Colors.white70,
                  ),
                  onPressed: () async {
                    if (_isFullscreen) {
                      await _exitFullscreen();
                    } else {
                      await _enterFullscreen();
                    }
                  },
                ),
            ],
          ),
          body: Container(
            decoration: _layoutMode == HomeLayoutMode.tiles
                ? BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        base.withOpacity(1.0),
                        baseLight,
                      ],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                  )
                : const BoxDecoration(
                    color: Color(0xFFF3F3F3),
                  ),
            child: SafeArea(
              top: false,
              bottom: true,
              child: Padding(
                padding: EdgeInsets.all(baseMargin),
                child: _layoutMode == HomeLayoutMode.tiles
                    ? RoundButtonGrid(
                        buttonGroups:
                            isLandscape ? buttonsLandscape : buttonsPortrait,
                        onTap: _onTap,
                        onLongPress: (k) => _editLabel(k),
                        getColor: _tileColor,
                        getIcon: _iconFor,
                        showLabels: true,
                        fixedItemSize: isLandscape
                            ? fixedLandscapeSize
                            : fixedPortraitSize,
                        rowAlignment: MainAxisAlignment.spaceEvenly,
                        columnAlignment: MainAxisAlignment.spaceEvenly,
                      )
                    : _buildExplorerHome(
                        context: context,
                        isLandscape: isLandscape,
                        buttonsPortrait: buttonsPortrait,
                        buttonsLandscape: buttonsLandscape,
                      ),
              ),
            ),
          ),
          floatingActionButton: FloatingActionButton(
            onPressed: _showRootPlusMenu,
            backgroundColor: Theme.of(context).colorScheme.primary,
            child: const Icon(
              Icons.add,
              color: Colors.white,
            ),
          ),
        );
      },
    );
  }

  List<List<Map<String, dynamic>>> _landscapeButtons3x6Ordered() {
    return [
      [
        {'key': '1', 'label': _labels['1'], 'icon': _iconFor('1')},
        {'key': '5', 'label': _labels['5'], 'icon': _iconFor('5')},
        {'key': '4', 'label': _labels['4'], 'icon': _iconFor('4')},
        {'key': '6', 'label': _labels['6'], 'icon': _iconFor('6')},
        {'key': '7', 'label': _labels['7'], 'icon': _iconFor('7')},
        {'key': '8', 'label': _labels['8'], 'icon': _iconFor('8')},
      ],
      [
        {'key': '2', 'label': _labels['2'], 'icon': _iconFor('2')},
        {'key': '3', 'label': _labels['3'], 'icon': _iconFor('3')},
        {
          'key': 'agenda',
          'label': _labels['agenda'],
          'icon': _iconFor('agenda'),
        },
        {
          'key': 'priorities',
          'label': _labels['priorities'],
          'icon': _iconFor('priorities'),
        },
        {'key': '9', 'label': _labels['9'], 'icon': _iconFor('9')},
        {'key': '10', 'label': _labels['10'], 'icon': _iconFor('10')},
      ],
      [
        {
          'key': 'tasks',
          'label': _labels['tasks'],
          'icon': _iconFor('tasks'),
        },
        {
          'key': 'bloc_note',
          'label': _labels['bloc_note'],
          'icon': _iconFor('bloc_note'),
        },
        {
          'key': 'search',
          'label': _labels['search'],
          'icon': _iconFor('search'),
        },
        {
          'key': 'archives',
          'label': _labels['archives'],
          'icon': _iconFor('archives'),
        },
        {
          'key': 'trash',
          'label': _labels['trash'],
          'icon': _iconFor('trash'),
        },
      ],
    ];
  }

  Widget _buildExplorerHome({
    required BuildContext context,
    required bool isLandscape,
    required List<List<Map<String, dynamic>>> buttonsPortrait,
    required List<List<Map<String, dynamic>>> buttonsLandscape,
  }) {
    final buttons = isLandscape ? buttonsLandscape : buttonsPortrait;
    final flatButtons = buttons.expand((row) => row).toList();

    const folderColor = Color(0xFFF7B500);

    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = isLandscape ? 5 : 3;

        final grid = GridView.builder(
          padding: const EdgeInsets.all(8),
          itemCount: flatButtons.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            mainAxisSpacing: 16,
            crossAxisSpacing: 16,
            childAspectRatio: isLandscape ? 4 / 3 : 3 / 4,
          ),
          itemBuilder: (context, index) {
            final b = flatButtons[index];
            final key = b['key'] as String;
            final label = (b['label'] as String?) ?? '';

            return _ExplorerTile(
              label: label,
              iconData: _iconFor(key),
              folderColor: folderColor,
              onTap: () => _onTap(key),
              onLongPress: () => _editLabel(key),
            );
          },
        );

        if (!isLandscape || constraints.maxWidth < 700) {
          return grid;
        }

        return Row(
          children: [
            SizedBox(
              width: 260,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(8, 8, 8, 4),
                    child: Text(
                      'Dossiers',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      itemCount: flatButtons.length,
                      itemBuilder: (context, index) {
                        final b = flatButtons[index];
                        final key = b['key'] as String;
                        final label = (b['label'] as String?) ?? '';
                        return ListTile(
                          dense: true,
                          leading: Icon(
                            Icons.folder,
                            size: 20,
                            color: folderColor,
                          ),
                          title: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () => _onTap(key),
                          onLongPress: () => _editLabel(key),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            const VerticalDivider(width: 1),
            Expanded(child: grid),
          ],
        );
      },
    );
  }
}

class _ExplorerTile extends StatelessWidget {
  final String label;
  final IconData iconData;
  final Color folderColor;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const _ExplorerTile({
    required this.label,
    required this.iconData,
    required this.folderColor,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 1,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                iconData,
                size: 32,
                color: folderColor,
              ),
              const SizedBox(height: 8),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
