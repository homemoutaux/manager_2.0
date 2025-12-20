
// lib/widgets/add_task_dialog.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/firestore_service.dart';
import '../models/task.dart';

class AddTaskDialog extends StatefulWidget {
  const AddTaskDialog({super.key});

  @override
  State<AddTaskDialog> createState() => _AddTaskDialogState();
}

class _AddTaskDialogState extends State<AddTaskDialog> {
  final controller = TextEditingController();
  final service = FirestoreService();
  String? priority;
  DateTime? date;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Nouvel élément', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              TextField(controller: controller, decoration: const InputDecoration(labelText: 'Titre')),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: priority,
                hint: const Text('Priorité (facultatif)'),
                items: const [
                  DropdownMenuItem(value: 'court terme', child: Text('court terme')),
                  DropdownMenuItem(value: 'moyen terme', child: Text('moyen terme')),
                  DropdownMenuItem(value: 'long terme', child: Text('long terme')),
                ],
                onChanged: (v) => setState(()=> priority = v),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: date ?? DateTime.now(),
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2100),
                    helpText: 'Date (facultatif)',
                  );
                  if (picked != null) setState(()=> date = picked);
                },
                icon: const Icon(Icons.event),
                label: Text(date == null ? 'Choisir une date' : '${date!.day}/${date!.month}/${date!.year}'),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () async {
                      final title = controller.text.trim().isEmpty ? 'Sans titre' : controller.text.trim();
                      await service.addTask(Task(
                        id: '',
                        title: title,
                        priority: priority,
                        date: date,
                        content: '',
                        archived: false,
                        deleted: false,
                        createdAt: Timestamp.now(),
                      ));
                      if (!mounted) return;
                      Navigator.pop(context, true);
                    },
                    child: const Text('Sauvegarder'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
