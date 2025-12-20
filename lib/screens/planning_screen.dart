import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../widgets/na_app_bar.dart';

class PlanningScreen extends StatefulWidget {
  final DocumentReference<Map<String, dynamic>> docRef;
  final Color baseColor;

  const PlanningScreen({
    super.key,
    required this.docRef,
    required this.baseColor,
  });

  @override
  State<PlanningScreen> createState() => _PlanningScreenState();
}

class _PlanningScreenState extends State<PlanningScreen> {
  final DateFormat _dayFmt = DateFormat('dd/MM');
  final DateFormat _dowFmt = DateFormat.E('fr_FR');

  bool _loading = true;
  bool _saving = false;

  late DateTime _currentMonday;

  /// Noms affichés dans la colonne de gauche
  List<String> _names = <String>[];

  /// Grille : _grid[nom][dayIndex] = texte saisi (poste, horaire…)
  Map<String, Map<int, String>> _grid = <String, Map<int, String>>{};

  /// Grille d'absences : _absenceGrid[nom][dayIndex] = 'pending' | 'approved'
  Map<String, Map<int, String>> _absenceGrid = <String, Map<int, String>>{};

  /// Scroll horizontal : header et grille (séparés, mais synchronisés)
  final ScrollController _hHeaderController = ScrollController();
  final ScrollController _hBodyController = ScrollController();

  /// Scroll vertical : colonne des noms et grille (séparés, mais synchronisés)
  final ScrollController _namesController = ScrollController();
  final ScrollController _rowsController = ScrollController();

  /// Postes disponibles (depuis PlanningSettingsScreen -> settings/general.postes)
  List<String> _availablePosts = <String>[];

  /// Poste par défaut pour un salarié (nom complet -> poste par défaut)
  /// Alimenté surtout depuis la collection "employees" (champ "service").
  Map<String, String> _defaultPostByName = <String, String>{};

  @override
  void initState() {
    super.initState();
    _currentMonday = _mondayOf(DateTime.now());

    // Synchronisation horizontale header <-> grille
    _hHeaderController.addListener(() {
      if (_hBodyController.hasClients &&
          _hBodyController.offset != _hHeaderController.offset) {
        _hBodyController.jumpTo(_hHeaderController.offset);
      }
    });
    _hBodyController.addListener(() {
      if (_hHeaderController.hasClients &&
          _hHeaderController.offset != _hBodyController.offset) {
        _hHeaderController.jumpTo(_hBodyController.offset);
      }
    });

    // Synchronisation verticale noms <-> lignes
    _namesController.addListener(() {
      if (_rowsController.hasClients &&
          _rowsController.offset != _namesController.offset) {
        _rowsController.jumpTo(_namesController.offset);
      }
    });
    _rowsController.addListener(() {
      if (_namesController.hasClients &&
          _namesController.offset != _rowsController.offset) {
        _namesController.jumpTo(_rowsController.offset);
      }
    });

    _loadCurrentWeek();
  }

  @override
  void dispose() {
    _hHeaderController.dispose();
    _hBodyController.dispose();
    _namesController.dispose();
    _rowsController.dispose();
    super.dispose();
  }

  DateTime _mondayOf(DateTime d) {
    final int delta = (d.weekday - DateTime.monday);
    return DateTime(d.year, d.month, d.day).subtract(Duration(days: delta));
  }

  String get _weekKey => DateFormat('yyyy-MM-dd').format(_currentMonday);

  /// Trouve la liste de noms à utiliser pour une nouvelle semaine,
  /// en copiant la semaine existante la plus proche (en général la précédente).
  List<String> _namesForNewWeek(Map<String, dynamic> weeks, String targetWeekKey) {
    if (weeks.isEmpty) return <String>[];

    final keys = weeks.keys.toList()..sort(); // yyyy-MM-dd => tri chronologique
    List<String>? result;

    // On cherche d'abord la semaine précédente
    for (final k in keys.reversed) {
      if (k.compareTo(targetWeekKey) < 0) {
        final wk = weeks[k] as Map<String, dynamic>;
        final raw = (wk['names'] as List<dynamic>?) ?? <dynamic>[];
        result = raw.whereType<String>().toList();
        break;
      }
    }

    // Sinon, on prend la dernière semaine connue
    result ??= ((weeks[keys.last]['names'] as List<dynamic>?) ?? <dynamic>[])
        .whereType<String>()
        .toList();

    return result;
  }

  Future<void> _loadCurrentWeek() async {
    setState(() => _loading = true);
    try {
      final snap = await widget.docRef.get();
      final data = snap.data() ?? <String, dynamic>{};

      final weeks =
          (data['weeks'] as Map<String, dynamic>?) ?? <String, dynamic>{};
      final weekDataRaw =
          (weeks[_weekKey] as Map<String, dynamic>?) ?? <String, dynamic>{};

      // --- NOMS ---
      final rawNames =
          (weekDataRaw['names'] as List<dynamic>?) ?? <dynamic>[];

      if (rawNames.isEmpty && weeks.isNotEmpty) {
        // Cette semaine n'existe pas encore => on copie les noms
        // de la semaine existante la plus proche (typique : semaine précédente)
        _names = _namesForNewWeek(weeks, _weekKey);
      } else {
        _names = rawNames.whereType<String>().toList();
      }

      // --- GRID postes ---
      final rawGrid =
          (weekDataRaw['grid'] as Map<String, dynamic>?) ??
              <String, dynamic>{};

      _grid.clear();
      for (final name in _names) {
        final per =
            Map<String, dynamic>.from(rawGrid[name] ?? <String, dynamic>{});
        _grid[name] = per.map(
          (k, v) => MapEntry(int.tryParse(k) ?? 0, (v ?? '').toString()),
        );
      }

      // --- GRID absences ---
      final rawAbsence =
          (weekDataRaw['absenceGrid'] as Map<String, dynamic>?) ??
              <String, dynamic>{};
      _absenceGrid.clear();
      for (final name in _names) {
        final per =
            Map<String, dynamic>.from(rawAbsence[name] ?? <String, dynamic>{});
        _absenceGrid[name] = per.map(
          (k, v) => MapEntry(int.tryParse(k) ?? 0, (v ?? '').toString()),
        );
      }

      // Charger les postes + postes par défaut pour chaque nom
      try {
        final settingsSnap = await widget.docRef
            .collection('settings')
            .doc('general')
            .get();
        final sData = settingsSnap.data() ?? <String, dynamic>{};

        _availablePosts =
            ((sData['postes'] as List?) ?? <dynamic>[])
                .cast<String>();

        final defaultsRaw =
            (sData['defaultPosts'] as Map<String, dynamic>?) ??
                <String, dynamic>{};
        _defaultPostByName = defaultsRaw.map(
          (k, v) => MapEntry(k, (v ?? '').toString()),
        );
      } catch (_) {
        _availablePosts = <String>[];
        _defaultPostByName = <String, String>{};
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
        _scrollToTodayAfterBuild();
      }
    }
  }

  void _scrollToTodayAfterBuild() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToToday();
    });
  }

  void _scrollToToday() {
    if (!_hBodyController.hasClients) return;
    final today = DateTime.now();
    final monday = _currentMonday;
    final int index = today.difference(monday).inDays;
    if (index < 0 || index > 6) return;

    const double colWidth = 110;
    final double target = index * colWidth - colWidth;
    final double max = _hBodyController.position.maxScrollExtent;
    final double clamped = target.clamp(0.0, max);
    _hBodyController.jumpTo(clamped);
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final gridSerialized = <String, dynamic>{};
      for (final name in _names) {
        final per = _grid[name] ?? <int, String>{};
        gridSerialized[name] = per.map(
          (dayIndex, value) => MapEntry(dayIndex.toString(), value),
        );
      }

      final absenceSerialized = <String, dynamic>{};
      for (final name in _names) {
        final perAbs = _absenceGrid[name] ?? <int, String>{};
        absenceSerialized[name] = perAbs.map(
          (dayIndex, value) => MapEntry(dayIndex.toString(), value),
        );
      }

      await widget.docRef.set(
        {
          'type': 'planning',
          'weeks': {
            _weekKey: {
              'names': _names,
              'grid': gridSerialized,
              'absenceGrid': absenceSerialized,
            }
          },
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _persistPlanningSettings() async {
    try {
      await widget.docRef
          .collection('settings')
          .doc('general')
          .set(
        {
          'postes': _availablePosts,
          'defaultPosts': _defaultPostByName,
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
    } catch (_) {
      // On ignore les erreurs réseau ici, ce n'est pas bloquant pour le planning.
    }
  }

  // ----------- Ajout / suppression de noms -----------

  Future<void> _addName() async {
    await showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ListTile(
                title: Text('Ajouter un nom'),
                subtitle: Text(
                    'Depuis la liste des salariés ou saisie manuelle'),
              ),
              ListTile(
                leading: const Icon(Icons.people_alt_outlined),
                title: const Text('Depuis la liste des salariés'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await _addNameFromEmployees();
                },
              ),
              ListTile(
                leading: const Icon(Icons.edit),
                title: const Text('Saisie manuelle'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await _addNameManual();
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _addNameFromEmployees() async {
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
            content:
                Text('Aucun salarié actif trouvé dans "employees".'),
          ),
        );
        return;
      }

      final selectedId = await showDialog<String>(
        context: context,
        builder: (dialogCtx) {
          return AlertDialog(
            title: const Text('Choisir un salarié'),
            content: SizedBox(
              width: double.maxFinite,
              height: 360,
              child: ListView.builder(
                itemCount: docs.length,
                itemBuilder: (context, index) {
                  final data = docs[index].data();
                  final fullName = (data['fullName'] as String?) ?? '';
                  final service = (data['service'] as String?) ?? '';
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
            actions: [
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
      final fullName = (employee['fullName'] as String?) ?? '';
      final defaultPost = (employee['service'] as String?) ?? '';

      if (fullName.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Nom du salarié vide.')),
        );
        return;
      }

      setState(() {
        if (!_names.contains(fullName)) {
          _names.add(fullName);
        }
        if (defaultPost.isNotEmpty) {
          _defaultPostByName[fullName] = defaultPost;
          if (!_availablePosts.contains(defaultPost)) {
            _availablePosts.add(defaultPost);
          }
        }
      });

      await _persistPlanningSettings();
      await _save();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur chargement salariés : $e')),
      );
    }
  }

  Future<void> _addNameManual() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Ajouter un nom'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Nom',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () {
              final v = ctrl.text.trim();
              if (v.isEmpty) return;
              Navigator.pop(dialogCtx, v);
            },
            child: const Text('Ajouter'),
          ),
        ],
      ),
    );

    if (name == null || name.trim().isEmpty) return;
    final trimmed = name.trim();
    setState(() {
      if (!_names.contains(trimmed)) {
        _names.add(trimmed);
      }
      _defaultPostByName.putIfAbsent(trimmed, () => '');
    });
    await _save();
  }

  Future<void> _removeName(String name) async {
    final ok = await showDialog<bool>(
          context: context,
          builder: (dialogCtx) => AlertDialog(
            title: const Text('Supprimer ce nom ?'),
            content: Text('Supprimer "$name" du planning (toutes semaines) ?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx, false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogCtx, true),
                child: const Text('Supprimer'),
              ),
            ],
          ),
        ) ??
        false;
    if (!ok) return;

    setState(() {
      _names.remove(name);
      _grid.remove(name);
      _absenceGrid.remove(name);
      _defaultPostByName.remove(name);
    });

    // On enlève aussi le salarié de toutes les semaines du doc
    try {
      final snap = await widget.docRef.get();
      final data = snap.data() ?? <String, dynamic>{};
      final weeksRaw =
          (data['weeks'] as Map<String, dynamic>?) ?? <String, dynamic>{};

      final newWeeks = <String, dynamic>{};
      bool changed = false;

      weeksRaw.forEach((weekKey, wRaw) {
        final weekData = Map<String, dynamic>.from(wRaw as Map<String, dynamic>);
        final rawNames =
            (weekData['names'] as List<dynamic>?) ?? <dynamic>[];
        final names = rawNames.whereType<String>().toList();

        if (names.contains(name)) {
          names.removeWhere((n) => n == name);
          weekData['names'] = names;

          final rawGrid =
              (weekData['grid'] as Map<String, dynamic>?) ?? <String, dynamic>{};
          rawGrid.remove(name);
          weekData['grid'] = rawGrid;

          final rawAbsence =
              (weekData['absenceGrid'] as Map<String, dynamic>?) ??
                  <String, dynamic>{};
          rawAbsence.remove(name);
          weekData['absenceGrid'] = rawAbsence;

          changed = true;
        }
        newWeeks[weekKey] = weekData;
      });

      if (changed) {
        await widget.docRef.set(
          {
            'weeks': newWeeks,
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
      }
    } catch (_) {
      // pas grave si ça rate, on aura au moins nettoyé la semaine courante
    }

    await _persistPlanningSettings();
    await _save();
  }

  // ----------- Édition des cellules (poste / horaire par jour) -----------

  Future<void> _editCell(String name, int dayIndex) async {
    final current = _grid[name]?[dayIndex] ?? '';
    final defaultPost = _defaultPostByName[name] ?? '';

    // Si la case est vide, on pré-remplit avec le poste par défaut si connu
    final initialText = current.isNotEmpty
        ? current
        : (defaultPost.isNotEmpty ? defaultPost : '');

    final ctrl = TextEditingController(text: initialText);

    final value = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text('Planning pour $name'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_availablePosts.isNotEmpty) ...[
              const Text(
                'Postes suggérés',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _availablePosts.map((p) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ActionChip(
                        label: Text(p),
                        onPressed: () {
                          ctrl.text = p;
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: ctrl,
              decoration: const InputDecoration(
                labelText: 'Texte (poste, horaire...)',
                border: OutlineInputBorder(),
              ),
              autofocus: true,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, ''),
            child: const Text('Effacer'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogCtx, ctrl.text.trim()),
            child: const Text('OK'),
          ),
        ],
      ),
    );

    if (value == null) return;

    setState(() {
      final per = _grid.putIfAbsent(name, () => <int, String>{});
      if (value.isEmpty) {
        per.remove(dayIndex);
      } else {
        per[dayIndex] = value;
      }
    });
    await _save();
  }

  void _prevWeek() {
    setState(() {
      _currentMonday =
          _currentMonday.subtract(const Duration(days: 7));
    });
    _loadCurrentWeek();
  }

  void _nextWeek() {
    setState(() {
      _currentMonday =
          _currentMonday.add(const Duration(days: 7));
    });
    _loadCurrentWeek();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        appBar: NAAppBar(
          title: 'Planning RH',
          backgroundColor: widget.baseColor,
          foregroundColor: Colors.white,
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final days = List<DateTime>.generate(
      7,
      (i) => _currentMonday.add(Duration(days: i)),
    );

    return Scaffold(
      appBar: NAAppBar(
        title: 'Planning RH',
        backgroundColor: widget.baseColor,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.save),
            onPressed: _save,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left),
                  onPressed: _prevWeek,
                ),
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        'Semaine ${_weekNumber(_currentMonday)}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        '${_dayFmt.format(days.first)} – ${_dayFmt.format(days.last)}',
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right),
                  onPressed: _nextWeek,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                ElevatedButton.icon(
                  onPressed: _addName,
                  icon: const Icon(Icons.person_add),
                  label: const Text('Ajouter un nom'),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          // 🔒 Plus d’InteractiveViewer : la ligne des dates reste figée
          Expanded(
            child: _buildGrid(days),
          ),
          if (_saving)
            const Padding(
              padding: EdgeInsets.all(8),
              child: CircularProgressIndicator(),
            ),
        ],
      ),
    );
  }

  Widget _buildGrid(List<DateTime> days) {
    const double colWidth = 110;
    const double nameColumnWidth = 150; // colonne noms plus étroite
    final double totalWidth = days.length * colWidth;

    final borderColor = Colors.grey.shade400;
    final cellBorderColor = Colors.grey.shade300;

    return SizedBox(
      height: double.infinity,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Colonne fixe des noms
          SizedBox(
            width: nameColumnWidth,
            child: Column(
              children: [
                Container(
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade200,
                    border: Border(
                      bottom: BorderSide(color: borderColor, width: 1),
                      right: BorderSide(color: borderColor, width: 1),
                    ),
                  ),
                  child: const Text(
                    'Nom',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    controller: _namesController,
                    itemCount: _names.length,
                    itemBuilder: (context, index) {
                      final name = _names[index];
                      return InkWell(
                        onLongPress: () => _removeName(name),
                        child: Container(
                          height: 48,
                          alignment: Alignment.centerLeft,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                  color: cellBorderColor, width: 1),
                              right: BorderSide(
                                  color: borderColor, width: 1),
                            ),
                          ),
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          // Séparation verticale
          Container(
            width: 1,
            height: double.infinity,
            color: borderColor,
          ),
          // Partie scrollable (jours + cellules)
          Expanded(
            child: Column(
              children: [
                SizedBox(
                  height: 48,
                  child: SingleChildScrollView(
                    controller: _hHeaderController,
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: totalWidth,
                      child: Row(
                        children: [
                          for (int i = 0; i < days.length; i++)
                            SizedBox(
                              width: colWidth,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: Colors.grey.shade200,
                                  border: Border(
                                    bottom: BorderSide(
                                        color: borderColor, width: 1),
                                    right: BorderSide(
                                        color: borderColor, width: 1),
                                  ),
                                ),
                                padding: const EdgeInsets.all(2),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        _dowFmt.format(days[i]),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      Text(_dayFmt.format(days[i])),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Scrollbar(
                    controller: _rowsController,
                    thumbVisibility: true,
                    child: SingleChildScrollView(
                      controller: _hBodyController,
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                        width: totalWidth,
                        child: ListView.builder(
                          controller: _rowsController,
                          itemCount: _names.length,
                          itemBuilder: (context, rowIndex) {
                            final name = _names[rowIndex];
                            return SizedBox(
                              height: 48,
                              child: Row(
                                children: [
                                  for (int dayIndex = 0;
                                      dayIndex < days.length;
                                      dayIndex++)
                                    _buildCell(
                                      name,
                                      dayIndex,
                                      colWidth,
                                      cellBorderColor,
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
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

  Widget _buildCell(
    String name,
    int dayIndex,
    double width,
    Color borderColor,
  ) {
    final value = _grid[name]?[dayIndex] ?? '';
    final status = _absenceGrid[name]?[dayIndex] ?? '';

    Color bg;
    if (status == 'pending') {
      // Demande de congé en attente -> orange
      bg = Colors.orange.shade200;
    } else if (status == 'approved') {
      // Demande de congé validée -> rouge (absence)
      bg = Colors.red.shade300;
    } else {
      bg = Colors.white;
    }

    return InkWell(
      onTap: () => _editCell(name, dayIndex),
      child: Container(
        width: width,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: bg,
          border: Border.all(color: borderColor, width: 1),
        ),
        child: Text(
          value,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
        ),
      ),
    );
  }

  int _weekNumber(DateTime date) {
    final int dayOfYear = int.parse(DateFormat('D').format(date));
    return ((dayOfYear - date.weekday + 10) ~/ 7);
  }
}
