import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/firestore_service.dart';
import '../models/task.dart';
import 'colors_customization_screen.dart';
import '../widgets/na_app_bar.dart';

class PrioritiesScreen extends StatefulWidget {
  const PrioritiesScreen({super.key});

  @override
  State<PrioritiesScreen> createState() => _PrioritiesScreenState();
}

class _PrioritiesScreenState extends State<PrioritiesScreen>
    with SingleTickerProviderStateMixin {
  final FirestoreService _service = FirestoreService();
  late TabController _tabController;
  final List<String> _levels = ['court terme', 'moyen terme', 'long terme'];

  Color pageColor = Colors.purple;     // fond
  Color textOnColor = Colors.white;    // texte sur fond

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _levels.length, vsync: this);
    _loadCustomColors();
  }

  Future<void> _loadCustomColors() async {
    final prefs = await SharedPreferences.getInstance();
    final sBg = prefs.getString('color_priorities');
    final sTx = prefs.getString('textcolor_priorities');
    setState(() {
      if (sBg != null) { try { pageColor = Color(int.parse(sBg)); } catch (_) {} }
      if (sTx != null) { try { textOnColor = Color(int.parse(sTx)); } catch (_) {} }
    });
  }

  Future<void> _openColorCustomization() async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ColorsCustomizationScreen(
          focusKey: 'priorities',
          currentColor: pageColor,
        ),
      ),
    );
    if (changed == true) await _loadCustomColors();
  }

  void _addTask() async {
    final controller = TextEditingController();
    String? priority;
    DateTime? date;

    await showDialog(
      context: context,
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Nouvelle Tâche Prioritaire',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                const SizedBox(height: 20),
                TextField(decoration: const InputDecoration(labelText: 'Titre'), controller: controller),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: priority,
                  hint: const Text('Priorité'),
                  items: _levels.map((p) => DropdownMenuItem(value: p, child: Text(p))).toList(),
                  onChanged: (v) => priority = v,
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: () async {
                    final selected = await showDatePicker(
                      context: context,
                      initialDate: DateTime.now(),
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2100),
                    );
                    if (selected != null) date = selected;
                  },
                  icon: const Icon(Icons.date_range),
                  label: const Text('Choisir une date'),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () async {
                        await _service.addTask(
                          Task(
                            id: '',
                            title: controller.text.isEmpty ? 'Sans titre' : controller.text,
                            priority: priority,
                            date: date,
                            content: '',
                            archived: false,
                            deleted: false,
                            createdAt: Timestamp.now(),
                          ),
                        );
                        if (!mounted) return;
                        Navigator.pop(context);
                      },
                      child: const Text('Sauvegarder'),
                    ),
                  ],
                )
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildList(String level) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('priorities')
          .where('priority', isEqualTo: level)
          .snapshots(),
      builder: (_, snapshot) {
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());

        final docs = snapshot.data!.docs;
        if (docs.isEmpty) {
          return Center(
            child: Text('Aucune tâche', style: TextStyle(color: textOnColor.withOpacity(0.85))),
          );
        }

        return ListView(
          children: docs.map((d) {
            final task = Task.fromDoc(d);
            return Card(
              color: Colors.white,
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: ListTile(
                title: Text(task.title, style: const TextStyle(color: Colors.black)),
                subtitle: Text(
                  'Date: ${task.date?.toString().split(' ')[0] ?? "aucune"}',
                  style: const TextStyle(color: Colors.black54),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Archiver',
                      icon: const Icon(Icons.archive),
                      onPressed: () => _service.archiveTask('priorities', task.id),
                    ),
                    IconButton(
                      tooltip: 'Supprimer',
                      icon: const Icon(Icons.delete),
                      onPressed: () => _service.softDeleteTask('priorities', task.id),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final bgTop = pageColor.withOpacity(0.14);
    final bgBottom = pageColor.withOpacity(0.06);

    return Scaffold(
      appBar: NAAppBar(
        title: 'Priorités',
        backgroundColor: pageColor,
        foregroundColor: textOnColor,
        onColorTap: _openColorCustomization,
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: pageColor,
        onPressed: _addTask,
        child: Icon(Icons.add, color: textOnColor),
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [bgTop, bgBottom],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: Column(
          children: [
            Container(
              color: pageColor.withOpacity(0.95),
              child: TabBar(
                controller: _tabController,
                tabs: _levels.map((level) => Tab(text: level.toUpperCase())).toList(),
                labelColor: textOnColor,
                unselectedLabelColor: textOnColor.withOpacity(0.7),
                labelStyle: const TextStyle(fontWeight: FontWeight.bold),
                unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.normal),
                indicatorColor: Colors.transparent,
              ),
            ),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: _levels.map(_buildList).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
