import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../widgets/na_app_bar.dart';

class PolyCompetenceScreen extends StatefulWidget {
  final DocumentReference<Map<String, dynamic>> docRef;
  final Color color;

  const PolyCompetenceScreen({
    super.key,
    required this.docRef,
    required this.color,
  });

  @override
  State<PolyCompetenceScreen> createState() => _PolyCompetenceScreenState();
}

class _PolyCompetenceScreenState extends State<PolyCompetenceScreen> {
  bool _loading = true;
  bool _saving = false;

  List<String> _employees = <String>[]; // lignes
  List<String> _skills = <String>[];    // colonnes

  // levels[employee][skill] = '0'..'4' ou ''
  Map<String, Map<String, String>> _levels =
      <String, Map<String, String>>{};

  final ScrollController _hController = ScrollController();
  final ScrollController _rowsController = ScrollController();
  final ScrollController _employeesController = ScrollController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _hController.dispose();
    _rowsController.dispose();
    _employeesController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final snap = await widget.docRef.get();
      final data = snap.data() ?? <String, dynamic>{};

      final eRaw = (data['employees'] as List<dynamic>?) ?? <dynamic>[];
      final sRaw = (data['skills'] as List<dynamic>?) ?? <dynamic>[];
      _employees = eRaw.whereType<String>().toList();
      _skills = sRaw.whereType<String>().toList();

      final rawLevels =
          (data['levels'] as Map<String, dynamic>?) ?? <String, dynamic>{};
      _levels.clear();
      for (final emp in _employees) {
        final per = Map<String, dynamic>.from(rawLevels[emp] ?? <String, dynamic>{});
        _levels[emp] = per.map(
          (k, v) => MapEntry(k, (v ?? '').toString()),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final rawLevels = <String, dynamic>{};
      for (final emp in _employees) {
        rawLevels[emp] = _levels[emp] ?? <String, String>{};
      }

      await widget.docRef.set(
        {
          'type': 'polycompetence',
          'employees': _employees,
          'skills': _skills,
          'levels': rawLevels,
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // --------------- Intégration liste salariés ----------------

  Future<void> _addEmployee() async {
    await showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ListTile(
                title: Text('Ajouter un collaborateur'),
                subtitle: Text('Depuis la liste des salariés ou saisie manuelle'),
              ),
              ListTile(
                leading: const Icon(Icons.people_alt_outlined),
                title: const Text('Depuis la liste des salariés'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await _addEmployeeFromEmployees();
                },
              ),
              ListTile(
                leading: const Icon(Icons.edit),
                title: const Text('Saisie manuelle'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await _addEmployeeManual();
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _addEmployeeFromEmployees() async {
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
            content: Text('Aucun salarié actif trouvé dans "employees".'),
          ),
        );
        return;
      }

      final selectedId = await showDialog<String>(
        context: context,
        builder: (dialogCtx) => AlertDialog(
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
                if (fullName.isEmpty) return const SizedBox.shrink();
                return ListTile(
                  title: Text(fullName),
                  subtitle: service.isNotEmpty ? Text(service) : null,
                  onTap: () => Navigator.pop(dialogCtx, docs[index].id),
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
        ),
      );

      if (selectedId == null) return;
      final employee =
          docs.firstWhere((d) => d.id == selectedId).data();
      final fullName = (employee['fullName'] as String?) ?? '';
      if (fullName.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Nom du salarié vide.')),
        );
        return;
      }

      setState(() {
        if (!_employees.contains(fullName)) {
          _employees.add(fullName);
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

  Future<void> _addEmployeeManual() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Ajouter un collaborateur'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            labelText: 'Nom',
            border: OutlineInputBorder(),
          ),
          autofocus: true,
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

    setState(() {
      if (!_employees.contains(name.trim())) {
        _employees.add(name.trim());
      }
    });
    await _save();
  }

  Future<void> _removeEmployee(String name) async {
    final ok = await showDialog<bool>(
          context: context,
          builder: (dialogCtx) => AlertDialog(
            title: const Text('Supprimer ce collaborateur ?'),
            content: Text('Supprimer "$name" de la grille ?'),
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
      _employees.remove(name);
      _levels.remove(name);
    });
    await _save();
  }

  Future<void> _addSkill() async {
    final ctrl = TextEditingController();
    final skill = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Ajouter une compétence / poste'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            labelText: 'Ex : Machine A, Réglage, Accueil…',
            border: OutlineInputBorder(),
          ),
          autofocus: true,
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
    if (skill == null || skill.trim().isEmpty) return;
    setState(() {
      if (!_skills.contains(skill.trim())) {
        _skills.add(skill.trim());
      }
    });
    await _save();
  }

  Future<void> _renameSkill(String skill) async {
    final ctrl = TextEditingController(text: skill);
    final newSkill = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Renommer la compétence'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogCtx, ctrl.text.trim()),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );

    if (newSkill == null || newSkill.isEmpty || newSkill == skill) return;

    setState(() {
      final idx = _skills.indexOf(skill);
      if (idx >= 0) {
        _skills[idx] = newSkill;
      }
      // déplacer les niveaux
      for (final emp in _employees) {
        final per = _levels.putIfAbsent(emp, () => <String, String>{});
        if (per.containsKey(skill)) {
          per[newSkill] = per[skill]!;
          per.remove(skill);
        }
      }
    });

    await _save();
  }

  Future<void> _removeSkill(String skill) async {
    final ok = await showDialog<bool>(
          context: context,
          builder: (dialogCtx) => AlertDialog(
            title: const Text('Supprimer cette compétence ?'),
            content: Text('Supprimer "$skill" de la grille ?'),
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
      _skills.remove(skill);
      for (final emp in _employees) {
        _levels[emp]?.remove(skill);
      }
    });
    await _save();
  }

  void _tapCell(String emp, String skill) {
    final per = _levels.putIfAbsent(emp, () => <String, String>{});
    final current = per[skill] ?? '';
    // cycle '', 1, 2, 3, 4
    String next;
    switch (current) {
      case '':
        next = '1';
        break;
      case '1':
        next = '2';
        break;
      case '2':
        next = '3';
        break;
      case '3':
        next = '4';
        break;
      default:
        next = '';
    }
    setState(() {
      if (next.isEmpty) {
        per.remove(skill);
      } else {
        per[skill] = next;
      }
    });
    _save();
  }

  Color _levelColor(String value) {
    switch (value) {
      case '1':
        return Colors.red.shade200;
      case '2':
        return Colors.orange.shade200;
      case '3':
        return Colors.lightGreen.shade200;
      case '4':
        return Colors.green.shade400;
      default:
        return Colors.white;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        appBar: NAAppBar(
          title: 'Grille polycompétence',
          backgroundColor: widget.color,
          foregroundColor: Colors.white,
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final double colWidth = 140;
    final double totalWidth = _skills.length * colWidth;

    return Scaffold(
      appBar: NAAppBar(
        title: 'Grille polycompétence',
        backgroundColor: widget.color,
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
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ElevatedButton.icon(
                  onPressed: _addEmployee,
                  icon: const Icon(Icons.person_add),
                  label: const Text('Ajouter un collaborateur'),
                ),
                ElevatedButton.icon(
                  onPressed: _addSkill,
                  icon: const Icon(Icons.add_chart),
                  label: const Text('Ajouter une compétence'),
                ),
                Chip(
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: const [
                      Text('1 = Débutant'),
                      SizedBox(width: 8),
                      Text('4 = Autonome / Référent'),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: InteractiveViewer(
              minScale: 0.7,
              maxScale: 2.2,
              boundaryMargin: const EdgeInsets.all(40),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Colonne employés
                  SizedBox(
                    width: 200,
                    child: Column(
                      children: [
                        Container(
                          height: 48,
                          alignment: Alignment.center,
                          child: const Text(
                            'Collaborateur',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        const Divider(height: 1),
                        Expanded(
                          child: ListView.builder(
                            controller: _employeesController,
                            itemCount: _employees.length,
                            itemBuilder: (context, index) {
                              final emp = _employees[index];
                              return InkWell(
                                onLongPress: () => _removeEmployee(emp),
                                child: Container(
                                  height: 48,
                                  alignment: Alignment.centerLeft,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8),
                                  child: Text(
                                    emp,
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
                  // Grille scrollable
                  Expanded(
                    child: Column(
                      children: [
                        SizedBox(
                          height: 48,
                          child: SingleChildScrollView(
                            controller: _hController,
                            scrollDirection: Axis.horizontal,
                            child: SizedBox(
                              width: totalWidth,
                              child: Row(
                                children: [
                                  for (final skill in _skills)
                                    SizedBox(
                                      width: colWidth,
                                      child: InkWell(
                                        onLongPress: () => _renameSkill(skill),
                                        child: Padding(
                                          padding: const EdgeInsets.all(2),
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(
                                              skill,
                                              textAlign: TextAlign.center,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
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
                        Expanded(
                          child: Scrollbar(
                            controller: _rowsController,
                            thumbVisibility: true,
                            child: SingleChildScrollView(
                              controller: _hController,
                              scrollDirection: Axis.horizontal,
                              child: SizedBox(
                                width: totalWidth,
                                child: ListView.builder(
                                  controller: _rowsController,
                                  itemCount: _employees.length,
                                  itemBuilder: (context, rowIndex) {
                                    final emp = _employees[rowIndex];
                                    return SizedBox(
                                      height: 48,
                                      child: Row(
                                        children: [
                                          for (final skill in _skills)
                                            _buildCell(emp, skill, colWidth),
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

  Widget _buildCell(String emp, String skill, double width) {
    final value = _levels[emp]?[skill] ?? '';
    final color = _levelColor(value);

    return InkWell(
      onTap: () => _tapCell(emp, skill),
      onLongPress: () {
        setState(() {
          _levels[emp]?.remove(skill);
        });
        _save();
      },
      child: Container(
        width: width,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color,
          border: Border.all(color: Colors.black12, width: 1),
        ),
        child: Text(
          value,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
