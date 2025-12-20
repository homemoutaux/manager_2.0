import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../widgets/na_app_bar.dart';

import '../services/biometric_helper.dart';
import '../services/security_settings_service.dart';
import '../services/pin_helper.dart';

/// Ecran "Demande de congés"
///
/// Firestore (doc item):
/// {
///   type: 'demande_conges',
///   employeeId: 'xxx' | null,
///   fullName: 'Prénom Nom',
///   service: 'Atelier',
///   requestDate: Timestamp,
///   status: 'pending' | 'approved',
///   employeeSigned: bool,
///   managerSigned: bool,
///   codes: {
///     '2025-11-25': 'CP',
///     '2025-11-26': 'RTT',
///   },
///   createdAt: Timestamp,
///   updatedAt: Timestamp,
/// }
class DemandeCongesScreen extends StatefulWidget {
  final DocumentReference<Map<String, dynamic>> docRef;
  final Color baseColor;

  const DemandeCongesScreen({
    super.key,
    required this.docRef,
    required this.baseColor,
  });

  @override
  State<DemandeCongesScreen> createState() => _DemandeCongesScreenState();
}

class _DemandeCongesScreenState extends State<DemandeCongesScreen> {
  final DateFormat _dayFmt = DateFormat('dd/MM');
  final DateFormat _dowFmt = DateFormat.E('fr_FR');
  final DateFormat _isoDateFmt = DateFormat('yyyy-MM-dd');
  // ✅ Format pour le titre du dossier (date de la demande)
  final DateFormat _titleFmt = DateFormat('dd/MM/yyyy');

  // Pour scroller automatiquement jusqu’à la date du jour
  final ScrollController _horizontalController = ScrollController();

  String? _employeeId;
  String? _fullName;
  String? _service;
  DateTime _requestDate = DateTime.now();

  bool _employeeSigned = false;
  bool _managerSigned = false;

  /// Map yyyy-MM-dd -> contrôleur texte (CP, RTT, etc.)
  final Map<String, TextEditingController> _dayCtrls = {};

  bool _loading = true;
  bool _saving = false;

  String _status = 'pending'; // 'pending' ou 'approved'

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

  late DateTime _startDate;
  late DateTime _endDate;

  @override
  void initState() {
    super.initState();
    _initDefaultRange();
    _load();
  }

  void _initDefaultRange() {
    final DateTime now = DateTime.now();
    // 2 mois en arrière, 4 mois en avant (comme l’agenda congés)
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
      final snap = await widget.docRef.get();
      final data = snap.data() ?? <String, dynamic>{};

      _employeeId = data['employeeId'] as String?;
      _fullName = data['fullName'] as String?;
      _service = data['service'] as String?;

      if (data['requestDate'] is Timestamp) {
        _requestDate = (data['requestDate'] as Timestamp).toDate();
      }

      _status = (data['status'] as String?) ?? 'pending';
      _employeeSigned = (data['employeeSigned'] as bool?) ?? false;
      _managerSigned = (data['managerSigned'] as bool?) ?? false;

      // Récupération des codes par jour
      final rawCodes =
          (data['codes'] as Map<String, dynamic>?) ?? <String, dynamic>{};
      _dayCtrls.clear();
      rawCodes.forEach((dayKey, val) {
        _dayCtrls[dayKey] =
            TextEditingController(text: (val ?? '').toString());
      });
    } finally {
      if (mounted) {
        setState(() => _loading = false);
        _scrollToTodayAfterBuild();
      }
    }
  }

  @override
  void dispose() {
    for (final c in _dayCtrls.values) {
      c.dispose();
    }
    _horizontalController.dispose();
    super.dispose();
  }

  void _scrollToTodayAfterBuild() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToToday());
  }

  void _scrollToToday() {
    if (!_horizontalController.hasClients) return;
    final days = _allDays;
    if (days.isEmpty) return;

    final today = DateTime.now();
    final index = days.indexWhere(
      (d) =>
          d.year == today.year &&
          d.month == today.month &&
          d.day == today.day,
    );
    if (index == -1) return;

    final target = index * 60.0 - 120.0; // petit décalage à gauche
    final max = _horizontalController.position.maxScrollExtent;
    final clamped = target.clamp(0.0, max);
    _horizontalController.jumpTo(clamped);
  }

  Future<void> _pickEmployee() async {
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
            content: Text(
              'Aucun salarié trouvé. Ajoute-les dans les réglages (engrenage).',
            ),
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
              height: 320,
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
          );
        },
      );

      if (selectedId == null) return;

      final employee =
          docs.firstWhere((d) => d.id == selectedId).data();
      setState(() {
        _employeeId = selectedId;
        _fullName = (employee['fullName'] as String?) ?? '';
        _service = (employee['service'] as String?) ?? '';
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur chargement salariés : $e')),
      );
    }
  }

  Future<void> _pickRequestDate() async {
    final now = DateTime.now();
    final first = DateTime(now.year - 2);
    final last = DateTime(now.year + 2);

    final d = await showDatePicker(
      context: context,
      initialDate: _requestDate,
      firstDate: first,
      lastDate: last,
      helpText: 'Date de la demande',
    );
    if (d != null) {
      setState(() {
        _requestDate = d;
      });
    }
  }

  Map<String, String> _buildCodesFromControllers() {
    final result = <String, String>{};
    _dayCtrls.forEach((dayKey, ctrl) {
      final v = ctrl.text.trim().toUpperCase();
      if (v.isNotEmpty) {
        result[dayKey] = v;
      }
    });
    return result;
  }

  /// Lundi de la semaine de [d]
  DateTime _mondayOf(DateTime d) {
    final int delta = d.weekday - DateTime.monday;
    return DateTime(d.year, d.month, d.day).subtract(Duration(days: delta));
  }

  Future<void> _saveAndPropagate() async {
    if (_fullName == null || _fullName!.trim().isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Choisis un salarié avant d\'enregistrer.'),
        ),
      );
      return;
    }
    if (_saving) return;

    final fullName = _fullName!.trim();
    final codes = _buildCodesFromControllers();
    final status = _managerSigned ? 'approved' : 'pending';

    // ✅ Titre = date de la demande (_requestDate)
    final String title = _titleFmt.format(_requestDate);

    setState(() {
      _saving = true;
      _status = status;
    });

    try {
      await widget.docRef.set(
        <String, dynamic>{
          'type': 'demande_conges',
          'title': title, // ✅ titre du dossier = jour de la demande
          'employeeId': _employeeId,
          'fullName': fullName,
          'service': _service,
          'requestDate': Timestamp.fromDate(_requestDate),
          'status': status,
          'employeeSigned': _employeeSigned,
          'managerSigned': _managerSigned,
          'codes': codes,
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );

      await _applyToAllAgendas(fullName, codes, status);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Demande de congés enregistrée.')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Renvoie la liste de noms pour une semaine nouvelle dans un planning,
  /// en copiant la semaine existante la plus proche.
  List<String> _namesForWeekFromWeeks(Map<String, dynamic> weeks, String targetWeekKey) {
    if (weeks.isEmpty) return <String>[];

    final keys = weeks.keys.toList()..sort(); // yyyy-MM-dd
    List<String>? result;

    // On cherche d'abord une semaine précédente
    for (final k in keys.reversed) {
      if (k.compareTo(targetWeekKey) < 0) {
        final wk = weeks[k] as Map<String, dynamic>;
        final raw = (wk['names'] as List<dynamic>?) ?? <dynamic>[];
        result = raw.whereType<String>().toList();
        break;
      }
    }

    // Sinon, on prend la dernière connue
    result ??= ((weeks[keys.last]['names'] as List<dynamic>?) ?? <dynamic>[])
        .whereType<String>()
        .toList();

    return result;
  }

  /// Applique la demande dans :
  /// - tous les agendas "conges"
  /// - tous les plannings "planning"
  ///
  /// 👉 Pour les plannings :
  ///    - si la semaine n'existe pas encore, on la crée
  ///    - on copie les noms de la semaine la plus proche
  ///    - on ajoute le salarié si besoin
  ///    - on marque l'absence dans absenceGrid
  Future<void> _applyToAllAgendas(
    String fullName,
    Map<String, String> codes,
    String status,
  ) async {
    if (codes.isEmpty) return;

    final db = FirebaseFirestore.instance;

    for (int i = 1; i <= 10; i++) {
      final collectionName = i.toString();

      final rubriquesSnap = await db
          .collection(collectionName)
          .where('deleted', isEqualTo: false)
          .where('archived', isEqualTo: false)
          .get();

      for (final rub in rubriquesSnap.docs) {
        final rubId = rub.id;
        final itemsRef =
            db.collection('$collectionName/$rubId/items');

        // 1) Agendas de CONGES
        final itemsCongesSnap = await itemsRef
            .where('type', isEqualTo: 'conges')
            .get();

        for (final agenda in itemsCongesSnap.docs) {
          final data = agenda.data();

          final rawNames =
              (data['names'] as List<dynamic>?) ?? <dynamic>[];
          final names = rawNames.whereType<String>().toList();

          if (!names.contains(fullName)) {
            continue; // cet agenda congés ne concerne pas ce salarié
          }

          final rawGrid =
              (data['grid'] as Map<String, dynamic>?) ?? <String, dynamic>{};
          final rawStatusGrid =
              (data['statusGrid'] as Map<String, dynamic>?) ??
                  <String, dynamic>{};

          final perNameGrid =
              Map<String, dynamic>.from(rawGrid[fullName] ?? <String, dynamic>{});
          final perNameStatus =
              Map<String, dynamic>.from(rawStatusGrid[fullName] ?? <String, dynamic>{});

          codes.forEach((dayKey, code) {
            perNameGrid[dayKey] = code;
            perNameStatus[dayKey] = status;
          });

          rawGrid[fullName] = perNameGrid;
          rawStatusGrid[fullName] = perNameStatus;

          await agenda.reference.update(<String, dynamic>{
            'grid': rawGrid,
            'statusGrid': rawStatusGrid,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }

        // 2) PLANNINGS (RH / production) : marquage local des absences
        final itemsPlanningSnap = await itemsRef
            .where('type', isEqualTo: 'planning')
            .get();

        for (final planning in itemsPlanningSnap.docs) {
          final data = planning.data();

          final rawWeeks =
              (data['weeks'] as Map<String, dynamic>?) ??
                  <String, dynamic>{};
          final weeks =
              Map<String, dynamic>.from(rawWeeks);

          // On vérifie d'abord que ce planning contient ce salarié
          // dans AU MOINS une semaine (sinon, on n'y touche pas).
          bool hasEmployee = false;
          rawWeeks.forEach((k, wRaw) {
            final w = wRaw as Map<String, dynamic>;
            final rawNames =
                (w['names'] as List<dynamic>?) ?? <dynamic>[];
            final names = rawNames.whereType<String>().toList();
            if (names.contains(fullName)) {
              hasEmployee = true;
            }
          });
          if (!hasEmployee) {
            continue; // ce planning ne concerne pas ce salarié
          }

          bool changed = false;

          codes.forEach((String dayKey, String code) {
            DateTime d;
            try {
              d = DateTime.parse(dayKey); // yyyy-MM-dd
            } catch (_) {
              return;
            }

            final DateTime monday = _mondayOf(d);
            final String weekKey =
                DateFormat('yyyy-MM-dd').format(monday);

            // On récupère la semaine, ou on la crée si nécessaire
            Map<String, dynamic> weekData;
            if (weeks[weekKey] != null) {
              weekData =
                  Map<String, dynamic>.from(weeks[weekKey] as Map<String, dynamic>);
            } else {
              weekData = <String, dynamic>{};
              // Noms copiés depuis la semaine la plus proche
              final namesForWeek = _namesForWeekFromWeeks(weeks, weekKey);
              weekData['names'] = namesForWeek;
            }

            final rawNames =
                (weekData['names'] as List<dynamic>?) ?? <dynamic>[];
            final List<String> names =
                rawNames.whereType<String>().toList();

            if (!names.contains(fullName)) {
              names.add(fullName);
              weekData['names'] = names;
            }

            final Map<String, dynamic> rawAbsence =
                (weekData['absenceGrid'] as Map<String, dynamic>?) ??
                    <String, dynamic>{};
            final Map<String, dynamic> absenceGrid =
                Map<String, dynamic>.from(rawAbsence);

            final Map<String, dynamic> perNameAbsence =
                Map<String, dynamic>.from(
                    absenceGrid[fullName] ?? <String, dynamic>{});

            final int dayIndex = d.difference(monday).inDays;
            if (dayIndex < 0 || dayIndex > 6) return;

            // pending => orange / approved => rouge dans PlanningScreen
            perNameAbsence['$dayIndex'] = status;

            absenceGrid[fullName] = perNameAbsence;
            weekData['absenceGrid'] = absenceGrid;
            weeks[weekKey] = weekData;
            changed = true;
          });

          if (changed) {
            await planning.reference.update(<String, dynamic>{
              'weeks': weeks,
              'updatedAt': FieldValue.serverTimestamp(),
            });
          }
        }
      }
    }
  }

  /// Gestion de la couleur des cases dans la DEMANDE :
  /// - vide  -> vert (disponible)
  /// - code + pas validé manager -> orange (demande en attente)
  /// - code + validé manager     -> bleu (validé)
  Color _backgroundForCell(String value) {
    final v = value.trim().toUpperCase();
    if (v.isEmpty) {
      return Colors.green.shade100; // dispo
    }
    if (!_managerSigned) {
      return Colors.orange.shade200; // demande posée, en attente
    }
    return Colors.blue.shade200; // demande validée par le manager
  }

  /// Authentification pour la signature manager (PIN ou biométrie)
  Future<bool> _requireManagerAuth() async {
    const key = 'demande_conges_manager';

    // On regarde s’il y a déjà une méthode choisie
    String method = await SecuritySettingsService.getAuthMethod(key);

    if (method != 'biometric' && method != 'pin') {
      // Première fois : on demande au manager ce qu’il veut utiliser
      final choice = await showDialog<String>(
        context: context,
        builder: (dialogCtx) {
          String selected = 'biometric';
          return StatefulBuilder(
            builder: (context, setState) {
              return AlertDialog(
                title: const Text('Sécuriser la validation'),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Text(
                      'Choisis la méthode pour valider les demandes de congés :',
                    ),
                    const SizedBox(height: 12),
                    RadioListTile<String>(
                      value: 'biometric',
                      groupValue: selected,
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() => selected = v);
                      },
                      title: const Text('Biométrie (empreinte / face)'),
                    ),
                    RadioListTile<String>(
                      value: 'pin',
                      groupValue: selected,
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() => selected = v);
                      },
                      title: const Text('Code PIN'),
                    ),
                  ],
                ),
                actions: <Widget>[
                  TextButton(
                    onPressed: () => Navigator.pop(dialogCtx),
                    child: const Text('Annuler'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(dialogCtx, selected),
                    child: const Text('Valider'),
                  ),
                ],
              );
            },
          );
        },
      );

      if (choice == null) return false;
      method = choice;
      await SecuritySettingsService.setAuthMethod(key, method);
    }

    if (method == 'biometric') {
      final ok = await BiometricHelper.authenticate(
        context: context,
        key: key,
        method: 'biometric',
        alwaysRequireAuth: true,
      );
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Échec de l\'authentification biométrique.'),
          ),
        );
      }
      return ok;
    }

    if (method == 'pin') {
      final hasPin = await PinHelper.hasPin(key);
      if (!hasPin) {
        final created = await _createPinForKey(key);
        if (!created) return false;
      }

      final ok = await PinHelper.checkPinDialog(context, key);
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Code PIN incorrect.')),
        );
      }
      return ok;
    }

    return false;
  }

  Future<bool> _createPinForKey(String key) async {
    final c1 = TextEditingController();
    final c2 = TextEditingController();

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        return AlertDialog(
          title: const Text('Créer un code PIN manager'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(
                controller: c1,
                keyboardType: TextInputType.number,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'PIN',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: c2,
                keyboardType: TextInputType.number,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Confirmer le PIN',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () async {
                final p1 = c1.text.trim();
                final p2 = c2.text.trim();
                if (p1.isEmpty || p1 != p2) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content:
                          Text('Les deux codes PIN doivent être identiques.'),
                    ),
                  );
                  return;
                }
                await PinHelper.savePin(p1, key);
                if (Navigator.canPop(dialogCtx)) {
                  Navigator.pop(dialogCtx, true);
                }
              },
              child: const Text('Enregistrer'),
            ),
          ],
        );
      },
    );

    return result == true;
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        appBar: NAAppBar(
          title: 'Demande de congés',
          backgroundColor: widget.baseColor,
          foregroundColor: Colors.white,
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final days = _allDays;

    return Scaffold(
      appBar: NAAppBar(
        title: 'Demande de congés',
        backgroundColor: widget.baseColor,
        foregroundColor: Colors.white,
        actions: <Widget>[
          IconButton(
            icon: const Icon(Icons.save),
            onPressed: _saveAndPropagate,
          ),
        ],
      ),
      body: Stack(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: <Widget>[
                _buildIdentityCard(),
                const SizedBox(height: 12),
                _buildLegend(),
                const SizedBox(height: 8),
                Expanded(
                  child: InteractiveViewer(
                    minScale: 0.7,
                    maxScale: 2.5,
                    boundaryMargin: const EdgeInsets.all(50),
                    child: _buildAgenda(days),
                  ),
                ),
                const SizedBox(height: 8),
                _buildSignaturesRow(),
              ],
            ),
          ),
          if (_saving)
            const Positioned(
              bottom: 12,
              right: 12,
              child: CircularProgressIndicator(),
            ),
        ],
      ),
    );
  }

  Widget _buildIdentityCard() {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      _fullName == null || _fullName!.isEmpty
                          ? 'Sélectionner un salarié'
                          : _fullName!,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: _service != null && _service!.isNotEmpty
                        ? Text('Service : $_service')
                        : null,
                    leading: CircleAvatar(
                      backgroundColor: widget.baseColor.withOpacity(0.15),
                      child: Icon(
                        Icons.person,
                        color: widget.baseColor,
                      ),
                    ),
                    onTap: _pickEmployee,
                  ),
                ),
                IconButton(
                  onPressed: _pickEmployee,
                  icon: const Icon(Icons.person_search),
                  tooltip: 'Choisir le salarié',
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'Statut : ${_status == 'approved' ? 'Validée' : 'En attente'}',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: _status == 'approved'
                          ? Colors.blue.shade700
                          : Colors.orange.shade700,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: _pickRequestDate,
                  icon: const Icon(Icons.today),
                  label: Text(
                    'Demande du ${DateFormat('dd/MM/yyyy').format(_requestDate)}',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLegend() {
    return Wrap(
      spacing: 12,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        const Text('Codes :'),
        for (final c in _allowedCodes)
          Chip(
            label: Text(c),
            visualDensity: VisualDensity.compact,
          ),
        const SizedBox(width: 16),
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
            const Text('Demande validée'),
          ],
        ),
      ],
    );
  }

  Widget _buildAgenda(List<DateTime> days) {
    final double totalWidth = days.length * 60.0;

    return SingleChildScrollView(
      controller: _horizontalController,
      scrollDirection: Axis.horizontal,
      child: SizedBox(
        width: totalWidth,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _buildDaysHeaderRow(days),
            const Divider(height: 1),
            SizedBox(
              height: 40,
              child: Row(
                children: <Widget>[
                  for (final d in days)
                    SizedBox(
                      width: 60,
                      child: _buildDayCell(d),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDaysHeaderRow(List<DateTime> days) {
    return SizedBox(
      height: 48,
      child: Row(
        children: <Widget>[
          for (final d in days)
            SizedBox(
              width: 60,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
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
                        style: const TextStyle(fontSize: 11),
                      ),
                      Text(
                        _dowFmt.format(d),
                        style: const TextStyle(fontSize: 10),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDayCell(DateTime day) {
    final key = _isoDateFmt.format(day);
    final ctrl =
        _dayCtrls.putIfAbsent(key, () => TextEditingController());
    final bg = _backgroundForCell(ctrl.text);

    return Container(
      margin: const EdgeInsets.all(1),
      padding: const EdgeInsets.symmetric(horizontal: 2),
      color: bg,
      child: TextField(
        controller: ctrl,
        maxLength: 3,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 11),
        decoration: const InputDecoration(
          isDense: true,
          counterText: '',
          border: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(vertical: 4),
        ),
        onChanged: (value) {
          setState(() {
            // juste pour rafraîchir les couleurs
          });
        },
      ),
    );
  }

  Widget _buildSignaturesRow() {
    return Row(
      children: <Widget>[
        Expanded(
          child: Card(
            child: CheckboxListTile(
              title: const Text('Signature salarié'),
              subtitle: const Text('Demande remplie et signée'),
              value: _employeeSigned,
              onChanged: (v) {
                setState(() {
                  _employeeSigned = v ?? false;
                });
              },
            ),
          ),
        ),
        Expanded(
          child: Card(
            child: CheckboxListTile(
              title: const Text('Signature manager'),
              subtitle: const Text('Validation de la demande'),
              value: _managerSigned,
              onChanged: (v) async {
                final target = v ?? false;
                final ok = await _requireManagerAuth();
                if (!ok) return;

                setState(() {
                  _managerSigned = target;
                });
                await _saveAndPropagate();
              },
            ),
          ),
        ),
      ],
    );
  }

  int _weekNumber(DateTime date) {
    final int dayOfYear = int.parse(DateFormat('D').format(date));
    return ((dayOfYear - date.weekday + 10) ~/ 7);
  }
}
