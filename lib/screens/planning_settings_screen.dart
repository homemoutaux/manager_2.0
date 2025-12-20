import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class PlanningSettingsScreen extends StatefulWidget {
  final DocumentReference<Map<String, dynamic>> docRef;
  final Color baseColor;
  const PlanningSettingsScreen({super.key, required this.docRef, required this.baseColor});

  @override
  State<PlanningSettingsScreen> createState() => _PlanningSettingsScreenState();
}

class _PlanningSettingsScreenState extends State<PlanningSettingsScreen> {
  final _posteCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  List<String> _postes = [];
  List<String> _names = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final snap = await widget.docRef.collection('settings').doc('general').get();
    final data = snap.data() ?? {};
    _postes = ((data['postes'] as List?) ?? []).cast<String>();
    _names = ((data['names'] as List?) ?? []).cast<String>();
    setState(() => _loading = false);
  }

  Future<void> _save() async {
    await widget.docRef.collection('settings').doc('general').set({
      'postes': _postes,
      'names': _names,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Paramètres enregistrés')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final base = widget.baseColor;
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    return Scaffold(
      appBar: AppBar(
        backgroundColor: base,
        title: const Text('Paramètres planning'),
        actions: [
          IconButton(icon: const Icon(Icons.save), onPressed: _save),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Postes', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: _postes.map((p) => Chip(
                label: Text(p),
                onDeleted: () => setState(() => _postes.remove(p)),
              )).toList(),
            ),
            Row(
              children: [
                Expanded(child: TextField(controller: _posteCtrl, decoration: const InputDecoration(labelText: 'Ajouter un poste'))),
                const SizedBox(width: 8),
                FilledButton(onPressed: () {
                  final v = _posteCtrl.text.trim();
                  if (v.isNotEmpty && !_postes.contains(v)) setState(() { _postes.add(v); _posteCtrl.clear(); });
                }, child: const Text('Ajouter')),
              ],
            ),
            const SizedBox(height: 24),
            const Text('Noms', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: _names.map((n) => Chip(
                label: Text(n),
                onDeleted: () => setState(() => _names.remove(n)),
              )).toList(),
            ),
            Row(
              children: [
                Expanded(child: TextField(controller: _nameCtrl, decoration: const InputDecoration(labelText: 'Ajouter un nom'))),
                const SizedBox(width: 8),
                FilledButton(onPressed: () {
                  final v = _nameCtrl.text.trim();
                  if (v.isNotEmpty && !_names.contains(v)) setState(() { _names.add(v); _nameCtrl.clear(); });
                }, child: const Text('Ajouter')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
