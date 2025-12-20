import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class EmployeesDirectoryScreen extends StatefulWidget {
  final Color baseColor;

  const EmployeesDirectoryScreen({super.key, required this.baseColor});

  @override
  State<EmployeesDirectoryScreen> createState() => _EmployeesDirectoryScreenState();
}

class _EmployeesDirectoryScreenState extends State<EmployeesDirectoryScreen> {
  bool _showInactive = false;

  Color get _color => widget.baseColor;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: _color,
        foregroundColor: Colors.white,
        title: const Text('Salariés'),
        actions: [
          IconButton(
            tooltip: _showInactive ? 'Voir les salariés actifs' : 'Voir les inactifs',
            icon: Icon(_showInactive ? Icons.visibility_off_rounded : Icons.visibility_rounded),
            onPressed: () {
              setState(() {
                _showInactive = !_showInactive;
              });
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: _color,
        onPressed: () => _showEmployeeDialog(),
        child: const Icon(Icons.person_add, color: Colors.white),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('employees')
            .where('active', isEqualTo: !_showInactive)
            .orderBy('lastName')
            .orderBy('firstName')
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Text('Erreur : ${snapshot.error}'),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data!.docs;
          if (docs.isEmpty) {
            return Center(
              child: Text(
                _showInactive
                    ? 'Aucun salarié inactif.'
                    : 'Aucun salarié. Ajoute-les avec le bouton +',
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(8),
            itemCount: docs.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final doc = docs[index];
              final data = doc.data() as Map<String, dynamic>;
              final fullName = (data['fullName'] as String?) ?? 'Sans nom';
              final service = (data['service'] as String?) ?? '';
              final active = (data['active'] as bool?) ?? true;

              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: _color.withOpacity(0.1),
                  child: Text(
                    _initialsFromName(fullName),
                    style: TextStyle(color: _color, fontWeight: FontWeight.bold),
                  ),
                ),
                title: Text(fullName),
                subtitle: service.isNotEmpty ? Text(service) : null,
                trailing: PopupMenuButton<String>(
                  onSelected: (value) => _onMenuSelected(value, doc),
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'edit',
                      child: Text('Modifier'),
                    ),
                    PopupMenuItem(
                      value: active ? 'archive' : 'unarchive',
                      child: Text(active ? 'Désactiver' : 'Réactiver'),
                    ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text('Supprimer définitivement'),
                    ),
                  ],
                ),
                onTap: () => _showEmployeeDialog(doc: doc),
              );
            },
          );
        },
      ),
    );
  }

  String _initialsFromName(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return (parts[0].isNotEmpty ? parts[0][0] : '') +
        (parts[1].isNotEmpty ? parts[1][0] : '');
  }

  Future<void> _onMenuSelected(String value, DocumentSnapshot doc) async {
    if (value == 'edit') {
      await _showEmployeeDialog(doc: doc);
    } else if (value == 'archive') {
      await doc.reference.update({'active': false});
    } else if (value == 'unarchive') {
      await doc.reference.update({'active': true});
    } else if (value == 'delete') {
      final ok = await showDialog<bool>(
            context: context,
            builder: (_) => AlertDialog(
              title: const Text('Supprimer ce salarié ?'),
              content: const Text('Cette action est définitive.'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Annuler'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Supprimer'),
                ),
              ],
            ),
          ) ??
          false;
      if (!ok) return;
      await doc.reference.delete();
    }
  }

  Future<void> _showEmployeeDialog({DocumentSnapshot? doc}) async {
    final data = (doc?.data() as Map<String, dynamic>?) ?? <String, dynamic>{};
    final firstNameCtrl = TextEditingController(text: data['firstName'] as String? ?? '');
    final lastNameCtrl = TextEditingController(text: data['lastName'] as String? ?? '');
    final serviceCtrl = TextEditingController(text: data['service'] as String? ?? '');

    final isEdit = doc != null;

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(isEdit ? 'Modifier le salarié' : 'Ajouter un salarié'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: lastNameCtrl,
              decoration: const InputDecoration(
                labelText: 'Nom',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: firstNameCtrl,
              decoration: const InputDecoration(
                labelText: 'Prénom',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: serviceCtrl,
              decoration: const InputDecoration(
                labelText: 'Service (optionnel)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );

    if (ok != true) return;
    final firstName = firstNameCtrl.text.trim();
    final lastName = lastNameCtrl.text.trim();
    final service = serviceCtrl.text.trim();
    if (lastName.isEmpty && firstName.isEmpty) return;

    final fullName = [firstName, lastName].where((s) => s.isNotEmpty).join(' ').trim();

    final payload = <String, dynamic>{
      'firstName': firstName,
      'lastName': lastName,
      'fullName': fullName,
      'service': service,
      'updatedAt': FieldValue.serverTimestamp(),
    };

    if (isEdit) {
      await doc!.reference.update(payload);
    } else {
      await FirebaseFirestore.instance.collection('employees').add({
        ...payload,
        'active': true,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
  }
}
