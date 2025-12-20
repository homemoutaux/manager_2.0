
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

import '../services/firestore_service.dart';
import '../models/task.dart';
import '../widgets/na_app_bar.dart';
import '../widgets/add_task_dialog.dart';

class AgendaTasksScreen extends StatefulWidget {
  const AgendaTasksScreen({super.key});

  @override
  State<AgendaTasksScreen> createState() => _AgendaTasksScreenState();
}

class _AgendaTasksScreenState extends State<AgendaTasksScreen> {
  final service = FirestoreService();
  final df = DateFormat('EEE d MMM', 'fr_FR');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pageColor = theme.colorScheme.primary;
    final textOnColor = theme.colorScheme.onPrimary;

    return Scaffold(
      appBar: NAAppBar(
        title: 'Agenda / Tâches',
        backgroundColor: pageColor,
        foregroundColor: textOnColor,
        actions: [
          IconButton(
            icon: const Icon(Icons.color_lens),
            onPressed: () { Navigator.pushNamed(context, '/colors'); },
            tooltip: 'Couleurs',
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openAddDialog,
        icon: const Icon(Icons.add),
        label: const Text('Ajouter'),
      ),
      body: DefaultTextStyle(
        style: TextStyle(color: theme.colorScheme.onBackground),
        child: _Body(service: service, df: df),
      ),
    );
  }

  Future<void> _openAddDialog() async {
    final theme = Theme.of(context);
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
                const Text('Nouvelle tâche', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                const SizedBox(height: 16),
                TextField(controller: controller, decoration: const InputDecoration(labelText: 'Titre')),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: priority,
                  hint: const Text('Priorité'),
                  items: const [
                    DropdownMenuItem(value: 'court terme', child: Text('court terme')),
                    DropdownMenuItem(value: 'moyen terme', child: Text('moyen terme')),
                    DropdownMenuItem(value: 'long terme', child: Text('long terme')),
                  ],
                  onChanged: (v) => priority = v,
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: date ?? DateTime.now(),
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2100),
                      helpText: 'Sélectionnez une date (facultatif)',
                    );
                    if (picked != null) setState(() => date = picked);
                  },
                  icon: const Icon(Icons.event),
                  label: Text(date == null ? 'Choisir une date' : DateFormat('EEEE d MMM yyyy','fr_FR').format(date!)),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () async {
                        await service.addTask(Task(
                          id: '',
                          title: controller.text.isEmpty ? 'Sans titre' : controller.text,
                          priority: priority,
                          date: date,
                          content: '',
                          archived: false,
                          deleted: false,
                          createdAt: Timestamp.now(),
                        ));
                        if (!mounted) return;
                        Navigator.pop(context);
                      },
                      child: const Text('Sauvegarder'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  final FirestoreService service;
  final DateFormat df;
  const _Body({required this.service, required this.df});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onBg = theme.colorScheme.onBackground.withOpacity(0.85);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ===== Agenda (datés) =====
          Text('Agenda', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          StreamBuilder<QuerySnapshot>(
            stream: service.getAgendaStream(),
            builder: (context, snap) {
              if (snap.hasError) return Text('Erreur agenda: ${snap.error}', style: const TextStyle(color: Colors.red));
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final tasks = snap.data!.docs.map((d) => Task.fromDoc(d)).where((t)=>!t.deleted).toList()
                ..sort((a,b) => (a.date ?? DateTime(2100)).compareTo(b.date ?? DateTime(2100)));
              if (tasks.isEmpty) return Text('Aucun élément planifié', style: TextStyle(color: onBg));
              return Column(children: tasks.map((t) => _TaskTile(task: t, subtitle: t.date!=null? df.format(t.date!): null, collection: 'agenda', service: service)).toList());
            },
          ),
          const SizedBox(height: 16),
          // ===== Priorités =====
          Text('Priorités', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          StreamBuilder<QuerySnapshot>(
            stream: service.getPrioritiesStream(),
            builder: (context, snap) {
              if (snap.hasError) return Text('Erreur priorités: ${snap.error}', style: const TextStyle(color: Colors.red));
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final tasks = snap.data!.docs.map((d) => Task.fromDoc(d)).where((t)=>!t.deleted).toList();
              final ct = tasks.where((t)=>t.priority=='court terme').toList();
              final mt = tasks.where((t)=>t.priority=='moyen terme').toList();
              final lt = tasks.where((t)=>t.priority=='long terme').toList();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _PrioritySection(label: 'Court terme', items: ct, service: service),
                  _PrioritySection(label: 'Moyen terme', items: mt, service: service),
                  _PrioritySection(label: 'Long terme', items: lt, service: service),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          // ===== Tâches (non planifiées / sans priorité) =====
          Text('Boîte de tâches', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          StreamBuilder<QuerySnapshot>(
            stream: service.getTasksStream(),
            builder: (context, snap) {
              if (snap.hasError) return Text('Erreur tâches: ${snap.error}', style: const TextStyle(color: Colors.red));
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final items = snap.data!.docs.map((d) => Task.fromDoc(d)).where((t)=>!t.deleted).toList();
              if (items.isEmpty) return Text('Aucune tâche libre', style: TextStyle(color: onBg));
              return Column(children: items.map((t) => _TaskTile(task: t, collection: 'tasks', service: service)).toList());
            },
          ),
          const SizedBox(height: 48),
        ],
      ),
    );
  }
}

class _PrioritySection extends StatelessWidget {
  final String label;
  final List<Task> items;
  final FirestoreService service;
  const _PrioritySection({required this.label, required this.items, required this.service});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(label, style: theme.textTheme.titleMedium),
        ),
        Column(children: items.map((t)=>_TaskTile(task: t, collection: 'priorities', service: service, subtitle: t.priority)).toList()),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _TaskTile extends StatelessWidget {
  final Task task;
  final String collection;
  final FirestoreService service;
  final String? subtitle;
  const _TaskTile({required this.task, required this.collection, required this.service, this.subtitle});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: ListTile(
        title: Text(task.title),
        subtitle: subtitle != null ? Text(subtitle!) : null,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.archive_outlined),
              tooltip: 'Archiver',
              onPressed: () => service.archiveTask(collection, task.id),
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Supprimer',
              onPressed: () => service.softDeleteTask(collection, task.id),
            ),
          ],
        ),
      ),
    );
  }
}
