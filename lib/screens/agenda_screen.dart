import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/firestore_service.dart';
import '../models/task.dart';
import 'colors_customization_screen.dart';
import '../widgets/na_app_bar.dart';

class AgendaScreen extends StatefulWidget {
  const AgendaScreen({super.key});

  @override
  State<AgendaScreen> createState() => _AgendaScreenState();
}

class _AgendaScreenState extends State<AgendaScreen> with TickerProviderStateMixin {
  final FirestoreService _service = FirestoreService();

  /// ❌ AVANT : late List<_WeekData> weeks;
  /// ✅ MAINTENANT : toujours initialisé, jamais null.
  List<_WeekData> weeks = const [];

  TabController? _tabController;
  bool _loading = true;

  // Couleurs
  Color pageColor = const Color(0xFF4FC3F7);
  Color textOnColor = Colors.white;

  @override
  void initState() {
    super.initState();
    _loadCustomColors();
    _loadTasks();
  }

  Future<void> _loadCustomColors() async {
    final prefs = await SharedPreferences.getInstance();
    final sBg = prefs.getString('color_agenda');
    final sTx = prefs.getString('textcolor_agenda');
    setState(() {
      if (sBg != null) {
        try {
          pageColor = Color(int.parse(sBg));
        } catch (_) {}
      }
      if (sTx != null) {
        try {
          textOnColor = Color(int.parse(sTx));
        } catch (_) {}
      }
    });
  }

  Future<void> _openColorCustomization() async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ColorsCustomizationScreen(
          focusKey: 'agenda',
          currentColor: pageColor,
        ),
      ),
    );
    if (changed == true) await _loadCustomColors();
  }

  @override
  void dispose() {
    _tabController?.dispose();
    super.dispose();
  }

  DateTime _stripTime(DateTime d) => DateTime(d.year, d.month, d.day);

  DateTime getMonday(DateTime date) {
    final d = _stripTime(date);
    return _stripTime(d.subtract(Duration(days: d.weekday - 1)));
  }

  DateTime getSunday(DateTime date) => getMonday(date).add(const Duration(days: 6));

  int getWeekNumber(DateTime date) {
    final monday = getMonday(date);
    final thursday = monday.add(const Duration(days: 3));
    final jan4 = DateTime(thursday.year, 1, 4);
    final firstWeekMonday = getMonday(jan4);
    return ((monday.difference(firstWeekMonday).inDays) ~/ 7) + 1;
  }

  int getWeekIsoYear(DateTime date) {
    final thursday = getMonday(date).add(const Duration(days: 3));
    return thursday.year;
  }

  Future<void> _loadTasks() async {
    try {
      final all = await _service.getAgendaTasks();
      final withDates = all.where((t) => t.date != null).toList();

      final List<_WeekData> weekData = [];

      if (withDates.isNotEmpty) {
        final mondays = withDates.map((t) => getMonday(t.date!)).toSet().toList()
          ..sort();
        for (final monday in mondays) {
          final sunday = monday.add(const Duration(days: 6));
          final tasksInWeek = withDates
              .where((t) =>
                  !t.archived &&
                  !t.deleted &&
                  t.date!.isAfter(monday.subtract(const Duration(days: 1))) &&
                  t.date!.isBefore(sunday.add(const Duration(days: 1))))
              .toList()
            ..sort((a, b) => a.date!.compareTo(b.date!));
          weekData.add(_WeekData(monday, sunday, tasksInWeek));
        }
      }

      final today = DateTime.now();
      final currentMonday = getMonday(today);
      final currentSunday = getSunday(today);

      final existingIndex =
          weekData.indexWhere((w) => w.monday.isAtSameMomentAs(currentMonday));
      if (existingIndex == -1) {
        int insertAt = 0;
        while (insertAt < weekData.length &&
            weekData[insertAt].monday.isBefore(currentMonday)) {
          insertAt++;
        }
        weekData.insert(
          insertAt,
          _WeekData(currentMonday, currentSunday, const []),
        );
      }

      final currentWeekIndex =
          weekData.indexWhere((w) => w.monday.isAtSameMomentAs(currentMonday));

      setState(() {
        weeks = weekData;
        _tabController?.dispose();
        _tabController = TabController(
          length: weeks.length,
          vsync: this,
          initialIndex: currentWeekIndex >= 0 ? currentWeekIndex : 0,
        );
        _loading = false;
      });
    } catch (e) {
      debugPrint('Erreur Agenda : $e');
      final today = DateTime.now();
      final fallbackWeek =
          _WeekData(getMonday(today), getSunday(today), const []);
      setState(() {
        weeks = [fallbackWeek];
        _tabController?.dispose();
        _tabController = TabController(length: 1, vsync: this, initialIndex: 0);
        _loading = false;
      });
    }
  }

  // ===== Fenêtre d’ajout : priorité (facultative) + date (facultative)
  void _addAgendaTask() async {
    final controller = TextEditingController();
    DateTime? date;
    String? priority; // null => pas de priorité

    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: pageColor,
        title: Text(
          'Nouveau RDV / Tâche Agenda',
          style: TextStyle(color: textOnColor),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: controller,
                decoration: InputDecoration(
                  labelText: 'Titre',
                  labelStyle: TextStyle(color: textOnColor),
                  enabledBorder: UnderlineInputBorder(
                    borderSide: BorderSide(color: textOnColor),
                  ),
                  focusedBorder: UnderlineInputBorder(
                    borderSide: BorderSide(color: textOnColor),
                  ),
                ),
                style: TextStyle(color: textOnColor),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: priority,
                dropdownColor: Colors.white,
                hint: const Text('Priorité (facultatif)'),
                items: const [
                  DropdownMenuItem(value: '', child: Text('sans priorité')),
                  DropdownMenuItem(
                      value: 'court terme',
                      child: Text('priorité court terme')),
                  DropdownMenuItem(
                      value: 'moyen terme',
                      child: Text('priorité moyen terme')),
                  DropdownMenuItem(
                      value: 'long terme',
                      child: Text('priorité long terme')),
                ],
                onChanged: (v) {
                  priority = (v ?? '').isEmpty ? null : v;
                },
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: pageColor,
                ),
                onPressed: () async {
                  final selected = await showDatePicker(
                    context: context,
                    initialDate: date ?? DateTime.now(),
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                  );
                  if (selected != null) {
                    date = selected;
                    if (mounted) setState(() {});
                  }
                },
                child: Text(
                  date == null
                      ? 'Choisir une date'
                      : DateFormat('dd/MM/yyyy').format(date!),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            style: TextButton.styleFrom(foregroundColor: textOnColor),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: pageColor,
            ),
            onPressed: () async {
              final title = controller.text.trim();
              if (title.isEmpty) return;

              if (priority != null && priority!.isNotEmpty) {
                // → collection "priorities"
                final newTask = Task(
                  id: '',
                  title: title,
                  priority: priority,
                  archived: false,
                  deleted: false,
                  createdAt: Timestamp.now(),
                );
                await _service.addTask(newTask);
              } else {
                // → collection "agenda"
                final DateTime dateToUse = date ?? DateTime.now();
                final newTask = Task(
                  id: '',
                  title: title,
                  date: dateToUse,
                  archived: false,
                  deleted: false,
                  createdAt: Timestamp.now(),
                );
                await _service.addTask(newTask);
              }

              if (!mounted) return;
              Navigator.pop(context);
              _loadTasks();
            },
            child: const Text('Ajouter'),
          ),
        ],
      ),
    );
  }

  void _reprogramTask(Task task) async {
    final newDate = await showDatePicker(
      context: context,
      initialDate: task.date ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (newDate != null) {
      await _service.updateTaskDate(task.id, newDate);
      await _loadTasks();
    }
  }

  Widget _buildTasksForWeek(_WeekData week) {
    final groupedByDate = <String, List<Task>>{};
    for (var task in week.tasks) {
      final dateKey = DateFormat('dd/MM/yyyy').format(task.date!);
      groupedByDate.putIfAbsent(dateKey, () => []).add(task);
    }

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [pageColor, pageColor.withOpacity(0.85)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: week.tasks.isEmpty
          ? Center(
              child: Text(
                'Aucune tâche cette semaine',
                style: TextStyle(color: textOnColor, fontSize: 16),
              ),
            )
          : ListView(
              children: groupedByDate.entries.map((entry) {
                final parsedDate =
                    DateFormat('dd/MM/yyyy').parse(entry.key);
                final weekdayName =
                    DateFormat('EEEE', 'fr_FR').format(parsedDate);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      color: Colors.white.withOpacity(0.2),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      child: Text(
                        '$weekdayName ${entry.key}',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: textOnColor,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    ...entry.value.map(
                      (t) => Card(
                        color: Colors.white,
                        margin: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        child: ListTile(
                          title: Text(
                            t.title,
                            style:
                                const TextStyle(color: Colors.black),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Reprogrammer',
                                icon: const Icon(
                                    Icons.calendar_today_outlined),
                                onPressed: () => _reprogramTask(t),
                              ),
                              IconButton(
                                tooltip: 'Archiver',
                                icon: const Icon(Icons.archive),
                                onPressed: () async {
                                  await _service.archiveTask(
                                      'agenda', t.id);
                                  await _loadTasks();
                                },
                              ),
                              IconButton(
                                tooltip: 'Corbeille',
                                icon: const Icon(Icons.delete),
                                onPressed: () async {
                                  await _service.softDeleteTask(
                                      'agenda', t.id);
                                  await _loadTasks();
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tabsBar = weeks.isNotEmpty
        ? Container(
            color: pageColor.withOpacity(0.95),
            child: TabBar(
              controller: _tabController,
              isScrollable: true,
              labelColor: textOnColor,
              unselectedLabelColor: textOnColor.withOpacity(0.7),
              indicatorColor: Colors.transparent,
              tabs: weeks.map((w) {
                final weekNumber = getWeekNumber(w.monday);
                final weekYear = getWeekIsoYear(w.monday);
                return Tab(
                  child: Row(
                    children: [
                      Container(
                        width: 24,
                        height: 24,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white,
                        ),
                        margin: const EdgeInsets.only(right: 6),
                        child: Text(
                          '$weekNumber',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Colors.black,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Text(
                          "’${(weekYear % 100).toString().padLeft(2, '0')}",
                          style: TextStyle(
                            fontSize: 12,
                            color: textOnColor.withOpacity(0.8),
                          ),
                        ),
                      ),
                      Text(
                        '${DateFormat('dd/MM').format(w.monday)}-'
                        '${DateFormat('dd/MM').format(w.sunday)}',
                        style: TextStyle(
                          fontSize: 13,
                          color: textOnColor,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          )
        : const SizedBox.shrink();

    return Scaffold(
      appBar: NAAppBar(
        title: 'Agenda',
        backgroundColor: pageColor,
        foregroundColor: textOnColor,
        onColorTap: _openColorCustomization,
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: pageColor,
        onPressed: _addAgendaTask,
        child: Icon(Icons.add, color: textOnColor),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                tabsBar,
                Expanded(
                  child: _tabController == null
                      ? const SizedBox.shrink()
                      : TabBarView(
                          controller: _tabController,
                          children:
                              weeks.map(_buildTasksForWeek).toList(),
                        ),
                ),
              ],
            ),
    );
  }
}

class _WeekData {
  final DateTime monday;
  final DateTime sunday;
  final List<Task> tasks;

  _WeekData(this.monday, this.sunday, this.tasks);
}
