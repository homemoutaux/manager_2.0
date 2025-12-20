import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../services/local_backup_service.dart';

class MaintenanceFixScreen extends StatefulWidget {
  const MaintenanceFixScreen({super.key});
  @override
  State<MaintenanceFixScreen> createState() => _MaintenanceFixScreenState();
}

class _MaintenanceFixScreenState extends State<MaintenanceFixScreen> {
  bool _busy = false;
  String _log = '';

  void _append(String s) {
    setState(() => _log += (s.endsWith('\n') ? s : '$s\n'));
  }

  Future<void> _ensureUpdatedAt() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _log = '';
    });

    final db = FirebaseFirestore.instance;
    int touched = 0;

    for (final col in LocalBackupService.allCollections()) {
      try {
        _append('⏳ $col …');
        final snap = await db.collection(col).get();
        for (final doc in snap.docs) {
          final data = doc.data();
          if (data['updatedAt'] == null) {
            await doc.reference
                .set({'updatedAt': FieldValue.serverTimestamp()}, SetOptions(merge: true));
            touched++;
          }
        }
        _append('✔ $col ok (${snap.size} docs, maj $touched)');
      } catch (e) {
        _append('⚠ $col erreur: $e');
      }
    }
    setState(() => _busy = false);
    _append('— Terminé — total maj: $touched');
  }

  Future<void> _inventory() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _log = '';
    });

    final db = FirebaseFirestore.instance;
    for (final col in LocalBackupService.allCollections()) {
      try {
        final snap = await db.collection(col).limit(1).get();
        final exists = snap.size > 0 ? '≥1 doc' : 'vide';
        _append('• $col : $exists');
      } catch (e) {
        _append('⚠ $col erreur: $e');
      }
    }
    setState(() => _busy = false);
    _append('— Inventaire terminé —');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Maintenance / Outils')),
      body: Column(
        children: [
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                onPressed: _busy ? null : _ensureUpdatedAt,
                icon: const Icon(Icons.update),
                label: const Text('Compléter updatedAt'),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : _inventory,
                icon: const Icon(Icons.inventory_2),
                label: const Text('Inventaire'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Container(
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface.withOpacity(0.6),
                borderRadius: BorderRadius.circular(12),
                boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(1, 2))],
              ),
              child: SingleChildScrollView(
                child: Text(
                  _log.isEmpty ? 'Logs…' : _log,
                  style: theme.textTheme.bodyMedium?.copyWith(fontFamily: 'monospace'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
