import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../widgets/na_app_bar.dart';

class CongesScreen extends StatefulWidget {
  final DocumentReference<Map<String, dynamic>> docRef;
  final Color baseColor;

  const CongesScreen({
    super.key,
    required this.docRef,
    required this.baseColor,
  });

  @override
  State<CongesScreen> createState() => _CongesScreenState();
}

class _CongesScreenState extends State<CongesScreen> {
  final DateFormat _dayFmt = DateFormat('dd/MM');
  final DateFormat _dowFmt = DateFormat.E('fr_FR');
  final DateFormat _isoDateFmt = DateFormat('yyyy-MM-dd');

  final ScrollController _horizontalController = ScrollController();
  final ScrollController _namesScrollController = ScrollController();
  final ScrollController _rowsScrollController = ScrollController();

  bool _loading = true;
  bool _saving = false;

  late DateTime _startDate;
  late DateTime _endDate;

  // Noms des salariés (lignes)
  List<String> _names = <String>[];

  // grid[name][dayKey] = code (CP, RTT, …)
  Map<String, Map<String, String>> _grid = <String, Map<String, String>>{};

  // statusGrid[name][dayKey] = 'pending' | 'approved'
  Map<String, Map<String, String>> _statusGrid =
      <String, Map<String, String>>{};

  static const List<String> _allowedCodes = <String>[
    'CP',
    'RTT',
    'CA',
    'MAL',
    'ABS',
    'CSS',
    'CET',
    'FER',
  ];

  @override
  void initState() {
    super.initState();
    _initDefaultRange();
    _load();
  }

  void _initDefaultRange() {
    final DateTime now = DateTime.now();
    _startDate = DateTime(now.year, now.month - 2, 1);
    _endDate = DateTime(now.year, now.month + 5, 0);
  }

  List<DateTime> get _allDays {
    final List<DateTime> days = <DateTime>[];
    DateTime d = DateTime(_startDate.year, _startDate.month, _startDate.day);
    while (!d.isAfter(_endDate)) {
      days.add(d);
      d = d.add(const Duration(days: 1));
    }
    return days;
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final DocumentSnapshot<Map<String, dynamic>> snap =
          await widget.docRef.get();
      final Map<String, dynamic> data = snap.data() ?? <String, dynamic>{};

      final List<dynamic> rawNames =
          (data['names'] as List<dynamic>?) ?? <dynamic>[];
      _names = rawNames.whereType<String>().toList();

      final Map<String, dynamic> rawGrid =
          (data['grid'] as Map<String, dynamic>?) ?? <String, dynamic>{};
      final Map<String, dynamic> rawStatusGrid =
          (data['statusGrid'] as Map<String, dynamic>?) ??
              <String, dynamic>{};

      _grid.clear();
      _statusGrid.clear();

      for (final String name in _names) {
        final Map<String, dynamic> perNameGrid =
            Map<String, dynamic>.from(rawGrid[name] ?? <String, dynamic>{});
        final Map<String, dynamic> perNameStatus =
            Map<String, dynamic>.from(
                rawStatusGrid[name] ?? <String, dynamic>{});

        _grid[name] = perNameGrid.map(
          (String k, dynamic v) => MapEntry(k, (v ?? '').toString()),
        );

        _statusGrid[name] = perNameStatus.map(
          (String k, dynamic v) => MapEntry(k, (v ?? '').toString()),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
        _scrollToTodayAfterBuild();
      }
    }
  }

  void _scrollToTodayAfterBuild() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToToday());
  }

  /// ✅ On se positionne sur la **semaine actuelle** (lundi),
  /// et si elle n’est pas dans la plage, on retombe sur le jour d’aujourd’hui.
  void _scrollToToday() {
    if (!_horizontalController.hasClients) return;
    final List<DateTime> days = _allDays;
    if (days.isEmpty) return;

    final DateTime today = DateTime.now();
    // lundi de la semaine actuelle
    final DateTime mondayOfWeek =
        today.subtract(Duration(days: today.weekday - 1));

    int index = days.indexWhere(
      (DateTime d) =>
          d.year == mondayOfWeek.year &&
          d.month == mondayOfWeek.month &&
          d.day == mondayOfWeek.day,
    );

    if (index == -1) {
      // Si le lundi n'est pas dans la plage, on essaye au moins le jour d'aujourd'hui
      index = days.indexWhere(
        (DateTime d) =>
            d.year == today.year &&
            d.month == today.month &&
            d.day == today.day,
      );
      if (index == -1) return;
    }

    final double target = index * 60.0 - 60.0; // petite marge à gauche
    final double max = _horizontalController.position.maxScrollExtent;
    final double clamped = target.clamp(0.0, max);
    _horizontalController.jumpTo(clamped);
  }

  @override
  void dispose() {
    _horizontalController.dispose();
    _namesScrollController.dispose();
    _rowsScrollController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final Map<String, dynamic> rawGrid = <String, dynamic>{};
      final Map<String, dynamic> rawStatus = <String, dynamic>{};

      for (final String name in _names) {
        rawGrid[name] = _grid[name] ?? <String, String>{};
        rawStatus[name] = _statusGrid[name] ?? <String, String>{};
      }

      await widget.docRef.set(
        <String, dynamic>{
          'type': 'conges',
          'names': _names,
          'grid': rawGrid,
          'statusGrid': rawStatus,
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // --------- Ajout / gestion des noms (collection employees + manuel) ---------

  Future<void> _addName() async {
    await showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (BuildContext ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const ListTile(
                title: Text(
                  'Ajouter un salarié au planning',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.people_alt_outlined),
                title: const Text('Depuis la liste des salariés'),
                subtitle: const Text('Collection "employees" (actifs)'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await _addNameFromEmployees();
                },
              ),
              ListTile(
                leading: const Icon(Icons.edit),
                title: const Text('Saisie manuelle'),
                subtitle: const Text('Nom libre, sans lien employé'),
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
      final QuerySnapshot<Map<String, dynamic>> snap = await FirebaseFirestore
          .instance
          .collection('employees')
          .where('active', isEqualTo: true)
          .orderBy('lastName')
          .orderBy('firstName')
          .get();

      final List<QueryDocumentSnapshot<Map<String, dynamic>>> docs = snap.docs;

      if (docs.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                'Aucun salarié actif trouvé dans "employees". Ajoute-les dans les réglages.'),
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
                  final Map<String, dynamic> data = docs[index].data();
                  final String fullName =
                      (data['fullName'] as String?) ?? '';
                  final String service =
                      (data['service'] as String?) ?? '';

                  if (fullName.isEmpty) return const SizedBox.shrink();

                  return ListTile(
                    title: Text(fullName),
                    subtitle:
                        service.isNotEmpty ? Text(service) : null,
                    onTap: () => Navigator.pop(dialogCtx, docs[index].id),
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

      final Map<String, dynamic> employee =
          docs.firstWhere((d) => d.id == selectedId).data();
      final String fullName = (employee['fullName'] as String?) ?? '';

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
      });
      await _save();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur chargement salariés : $e')),
      );
    }
  }

  Future<void> _addNameManual() async {
    final TextEditingController ctrl = TextEditingController();
    final String? name = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogCtx) {
        return AlertDialog(
          title: const Text('Ajouter un nom'),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Nom du salarié',
              border: OutlineInputBorder(),
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx, null),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () {
                final String v = ctrl.text.trim();
                if (v.isEmpty) return;
                Navigator.pop(dialogCtx, v);
              },
              child: const Text('Ajouter'),
            ),
          ],
        );
      },
    );

    if (name == null || name.trim().isEmpty) return;

    setState(() {
      if (!_names.contains(name.trim())) {
        _names.add(name.trim());
      }
    });
    await _save();
  }

  Future<void> _removeName(String name) async {
    final bool ok = await showDialog<bool>(
          context: context,
          builder: (BuildContext dialogCtx) => AlertDialog(
            title: const Text('Supprimer ce nom ?'),
            content: Text('Supprimer "$name" du planning congés ?'),
            actions: <Widget>[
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
      _statusGrid.remove(name);
    });
    await _save();
  }

  Color _cellColor(String code, String? status) {
    final String v = code.trim().toUpperCase();
    if (v.isEmpty) {
      return Colors.green.shade100; // dispo
    }
    if (status == 'pending') {
      return Colors.orange.shade200; // demande en attente
    }
    return Colors.blue.shade200; // validé
  }

  Future<void> _editCell(String name, String dayKey) async {
    final String currentCode = _grid[name]?[dayKey] ?? '';

    final String? chosen = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogCtx) {
        String selected = currentCode;

        return StatefulBuilder(
          builder: (BuildContext ctx, void Function(void Function()) setStateDialog) {
            return AlertDialog(
              title: Text('Congé pour $name'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const Text('Choisir un type de congé :'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _allowedCodes.map((String c) {
                      final bool sel = c == selected;
                      return ChoiceChip(
                        label: Text(c),
                        selected: sel,
                        onSelected: (_) {
                          setStateDialog(() {
                            selected = c;
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  TextButton.icon(
                    onPressed: () => Navigator.pop(dialogCtx, ''),
                    icon: const Icon(Icons.clear),
                    label: const Text('Effacer'),
                  ),
                ],
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.pop(dialogCtx, null),
                  child: const Text('Annuler'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogCtx, selected),
                  child: const Text('OK'),
                ),
              ],
            );
          },
        );
      },
    );

    if (chosen == null) return;

    setState(() {
      final Map<String, String> perName =
          _grid.putIfAbsent(name, () => <String, String>{});
      final Map<String, String> perStatus =
          _statusGrid.putIfAbsent(name, () => <String, String>{});

      if (chosen.isEmpty) {
        perName.remove(dayKey);
        perStatus.remove(dayKey);
      } else {
        perName[dayKey] = chosen;
        // Modification directe dans le planning = validé
        perStatus[dayKey] = 'approved';
      }
    });

    await _save();
  }

  @override
  Widget build(BuildContext context) {
    final List<DateTime> days = _allDays;

    if (_loading) {
      return Scaffold(
        appBar: NAAppBar(
          title: 'Planning congés',
          backgroundColor: widget.baseColor,
          foregroundColor: Colors.white,
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: NAAppBar(
        title: 'Planning congés',
        backgroundColor: widget.baseColor,
        foregroundColor: Colors.white,
        actions: <Widget>[
          IconButton(
            icon: const Icon(Icons.save),
            onPressed: _save,
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: <Widget>[
                ElevatedButton.icon(
                  onPressed: _addName,
                  icon: const Icon(Icons.person_add),
                  label: const Text('Ajouter un nom'),
                ),
                const SizedBox(width: 16),
                Expanded(child: _buildLegend()),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: InteractiveViewer(
              minScale: 0.7,
              maxScale: 2.5,
              boundaryMargin: const EdgeInsets.all(80),
              child: _buildGrid(days),
            ),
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

  Widget _buildLegend() {
    return Wrap(
      spacing: 12,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        const Text('Légende :'),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(width: 18, height: 18, color: Colors.green.shade100),
            const SizedBox(width: 4),
            const Text('Disponible'),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(width: 18, height: 18, color: Colors.orange.shade200),
            const SizedBox(width: 4),
            const Text('Demande en attente'),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(width: 18, height: 18, color: Colors.blue.shade200),
            const SizedBox(width: 4),
            const Text('Validé'),
          ],
        ),
      ],
    );
  }

  Widget _buildGrid(List<DateTime> days) {
    final double totalWidth = days.length * 60.0;

    return SizedBox(
      height: double.infinity,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // Colonne NOMS (fixe)
          SizedBox(
            width: 180,
            child: Column(
              children: <Widget>[
                Container(
                  height: 48,
                  alignment: Alignment.center,
                  child: const Text(
                    'NOM',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView.builder(
                    controller: _namesScrollController,
                    itemCount: _names.length,
                    itemBuilder: (BuildContext context, int index) {
                      final String name = _names[index];
                      return InkWell(
                        onLongPress: () => _removeName(name),
                        child: Container(
                          height: 40,
                          alignment: Alignment.centerLeft,
                          padding:
                              const EdgeInsets.symmetric(horizontal: 8),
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
          const VerticalDivider(width: 1),
          // Partie calendrier (scroll horizontal + vertical)
          Expanded(
            child: Column(
              children: <Widget>[
                // Ligne d’en-tête dates
                SizedBox(
                  height: 48,
                  child: SingleChildScrollView(
                    controller: _horizontalController,
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: totalWidth,
                      child: Row(
                        children: <Widget>[
                          for (final DateTime d in days)
                            SizedBox(
                              width: 60,
                              child: Padding(
                                padding: const EdgeInsets.all(2),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Text(
                                        'S${_weekNumber(d)}',
                                        style: const TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      Text(
                                        _dayFmt.format(d),
                                        style:
                                            const TextStyle(fontSize: 11),
                                      ),
                                      Text(
                                        _dowFmt.format(d),
                                        style:
                                            const TextStyle(fontSize: 10),
                                      ),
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
                const Divider(height: 1),
                // Lignes des salariés
                Expanded(
                  child: Scrollbar(
                    controller: _rowsScrollController,
                    thumbVisibility: true,
                    child: SingleChildScrollView(
                      controller: _horizontalController,
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                        width: totalWidth,
                        child: ListView.builder(
                          controller: _rowsScrollController,
                          itemCount: _names.length,
                          itemBuilder:
                              (BuildContext context, int rowIndex) {
                            final String name = _names[rowIndex];
                            return SizedBox(
                              height: 40,
                              child: Row(
                                children: <Widget>[
                                  for (final DateTime d in days)
                                    _buildCell(name, d),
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

  Widget _buildCell(String name, DateTime day) {
    final String dayKey = _isoDateFmt.format(day);
    final String code = _grid[name]?[dayKey] ?? '';
    final String? status = _statusGrid[name]?[dayKey];
    final Color bg = _cellColor(code, status);

    return InkWell(
      onTap: () => _editCell(name, dayKey),
      child: Container(
        width: 60,
        margin: const EdgeInsets.all(1),
        alignment: Alignment.center,
        color: bg,
        child: Text(
          code,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  int _weekNumber(DateTime date) {
    final int dayOfYear = int.parse(DateFormat('D').format(date));
    return ((dayOfYear - date.weekday + 10) ~/ 7);
  }
}
