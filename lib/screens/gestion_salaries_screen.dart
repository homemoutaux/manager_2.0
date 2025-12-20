import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../widgets/na_app_bar.dart';

/// Écran de gestion des salariés.
/// Les salariés sont stockés dans la collection Firestore [employeesCollection].
class GestionSalariesScreen extends StatefulWidget {
  const GestionSalariesScreen({super.key});

  @override
  State<GestionSalariesScreen> createState() => _GestionSalariesScreenState();
}

class _GestionSalariesScreenState extends State<GestionSalariesScreen> {
  /// Nom de la collection Firestore pour les salariés.
  /// Si tu as mis autre chose dans tes règles (ex: "salaries"),
  /// change simplement cette constante.
  static const String employeesCollection = 'employees';

  String _search = '';

  /// Ajout / édition d’un salarié.
  /// Si [doc] est null => création.
  /// Sinon => modification.
  Future<void> _showEditEmployeeDialog({QueryDocumentSnapshot<Map<String, dynamic>>? doc}) async {
    final bool isEdit = doc != null;
    final data = doc?.data();

    final firstNameCtrl = TextEditingController(text: (data?['firstName'] ?? '') as String);
    final lastNameCtrl  = TextEditingController(text: (data?['lastName'] ?? '') as String);
    final serviceCtrl   = TextEditingController(text: (data?['service'] ?? '') as String);
    bool active         = (data?['active'] ?? true) as bool;

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setSB) => AlertDialog(
          title: Text(isEdit ? 'Modifier le salarié' : 'Ajouter un salarié'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: lastNameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nom',
                    border: OutlineInputBorder(),
                  ),
                  textCapitalization: TextCapitalization.words,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: firstNameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Prénom',
                    border: OutlineInputBorder(),
                  ),
                  textCapitalization: TextCapitalization.words,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: serviceCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Service (atelier, bureau, etc.)',
                    border: OutlineInputBorder(),
                  ),
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: 12),
                CheckboxListTile(
                  value: active,
                  onChanged: (v) => setSB(() => active = v ?? true),
                  title: const Text('Salarié actif'),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(isEdit ? 'Enregistrer' : 'Ajouter'),
            ),
          ],
        ),
      ),
    );

    if (ok != true) return;

    final first = firstNameCtrl.text.trim();
    final last  = lastNameCtrl.text.trim();
    final svc   = serviceCtrl.text.trim();

    if (first.isEmpty && last.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Merci de saisir au moins un nom ou un prénom.')),
      );
      return;
    }

    final fullName = [last, first].where((s) => s.isNotEmpty).join(' ').trim();

    final payload = <String, dynamic>{
      'firstName': first,
      'lastName': last,
      'fullName': fullName,
      'service': svc,
      'active': active,
      'updatedAt': FieldValue.serverTimestamp(),
    };

    final col = FirebaseFirestore.instance.collection(employeesCollection);

    try {
      if (isEdit) {
        await doc!.reference.update(payload);
      } else {
        await col.add({
          ...payload,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur lors de la sauvegarde : $e')),
      );
    }
  }

  Future<void> _deleteEmployee(QueryDocumentSnapshot<Map<String, dynamic>> doc) async {
    final data = doc.data();
    final fullName = (data['fullName'] as String?) ?? 'Sans nom';

    final ok = await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('Supprimer ce salarié ?'),
            content: Text('Voulez-vous supprimer "$fullName" de la liste des salariés ?'),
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

    try {
      await doc.reference.delete();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur lors de la suppression : $e')),
      );
    }
  }

  bool _matchesSearch(Map<String, dynamic> data) {
    if (_search.trim().isEmpty) return true;
    final q = _search.trim().toLowerCase();
    final fullName = (data['fullName'] ?? '') as String;
    final first    = (data['firstName'] ?? '') as String;
    final last     = (data['lastName'] ?? '') as String;
    final svc      = (data['service'] ?? '') as String;

    final haystack = '$fullName $first $last $svc'.toLowerCase();
    return haystack.contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final baseColor = Theme.of(context).primaryColor;

    return Scaffold(
      appBar: NAAppBar(
        title: 'Gestion des salariés',
        backgroundColor: baseColor,
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                labelText: 'Rechercher (nom, prénom, service)',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
              onChanged: (value) => setState(() => _search = value),
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection(employeesCollection)
                  .orderBy('fullName')
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(child: Text('Erreur : ${snapshot.error}'));
                }

                final docsAll = snapshot.data?.docs ?? [];
                final docs = docsAll.where((d) => _matchesSearch(d.data())).toList();

                if (docs.isEmpty) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 32),
                      child: Text(
                        'Aucun salarié pour le moment.\n\nAjoute tes salariés avec le bouton + en bas à droite.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 16, color: Colors.black54),
                      ),
                    ),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 80),
                  itemCount: docs.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final doc = docs[index];
                    final data = doc.data();
                    final fullName = (data['fullName'] as String?) ?? '';
                    final first = (data['firstName'] as String?) ?? '';
                    final last = (data['lastName'] as String?) ?? '';
                    final svc = (data['service'] as String?) ?? '';
                    final active = (data['active'] ?? true) as bool;

                    final title = fullName.isNotEmpty
                        ? fullName
                        : [last, first].where((s) => s.isNotEmpty).join(' ').trim();

                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: active ? baseColor.withOpacity(0.85) : Colors.grey.shade400,
                        child: Text(
                          (title.isNotEmpty ? title[0] : '?').toUpperCase(),
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                      title: Text(
                        title.isEmpty ? 'Sans nom' : title,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: active ? Colors.black87 : Colors.black54,
                        ),
                      ),
                      subtitle: svc.isEmpty
                          ? (active ? const Text('Actif') : const Text('Inactif'))
                          : Text('$svc • ${active ? "Actif" : "Inactif"}'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Modifier',
                            icon: const Icon(Icons.edit),
                            onPressed: () => _showEditEmployeeDialog(doc: doc),
                          ),
                          IconButton(
                            tooltip: 'Supprimer',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => _deleteEmployee(doc),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: baseColor,
        onPressed: () => _showEditEmployeeDialog(),
        child: const Icon(Icons.person_add, color: Colors.white),
      ),
    );
  }
}
