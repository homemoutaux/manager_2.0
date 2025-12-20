import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/firestore_service.dart';
import 'colors_customization_screen.dart';
import '../widgets/na_app_bar.dart';

class TrashScreen extends StatefulWidget {
  const TrashScreen({super.key});

  @override
  State<TrashScreen> createState() => _TrashScreenState();
}

class _TrashScreenState extends State<TrashScreen> {
  final FirestoreService service = FirestoreService();

  // Couleurs par défaut (ancienne teinte + texte blanc)
  Color pageColor = Colors.teal.shade900;
  Color textOnColor = Colors.white;

  @override
  void initState() {
    super.initState();
    service.purgeOldTrash();
    _loadCustomColors();
  }

  Future<void> _loadCustomColors() async {
    final prefs = await SharedPreferences.getInstance();
    final sBg = prefs.getString('color_trash');
    final sTx = prefs.getString('textcolor_trash');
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
          focusKey: 'trash',
          currentColor: pageColor,
        ),
      ),
    );
    if (changed == true) await _loadCustomColors();
  }

  @override
  Widget build(BuildContext context) {
    final bgTop = pageColor.withOpacity(0.14);
    final bgBottom = pageColor.withOpacity(0.06);

    return Scaffold(
      appBar: NAAppBar(
        title: 'Corbeille',
        backgroundColor: pageColor,
        foregroundColor: textOnColor,
        onColorTap: _openColorCustomization,
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [bgTop, bgBottom],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection('trash')
              .orderBy('deletedAt', descending: true)
              .snapshots(),
          builder: (_, snapshot) {
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }

            final docs = snapshot.data!.docs;

            if (docs.isEmpty) {
              return Center(
                child: Text(
                  'Corbeille vide',
                  style: TextStyle(color: textOnColor.withOpacity(0.85)),
                ),
              );
            }

            return ListView(
              children: docs.map((d) {
                final data = d.data() as Map<String, dynamic>;
                final title = (data['title'] ?? '').toString();
                final from = (data['from'] ?? 'inconnue').toString();
                final fromLabel = (data['fromLabel'] ?? '').toString();

                final provenanceText =
                    fromLabel.isNotEmpty ? 'Provenance : $fromLabel' : 'Provenance : $from';

                return Card(
                  margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  color: Colors.white,
                  child: ListTile(
                    title: Text(title, style: const TextStyle(color: Colors.black)),
                    subtitle: Text(provenanceText, style: const TextStyle(color: Colors.black54)),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Restaurer',
                          icon: const Icon(Icons.restore, color: Colors.green),
                          onPressed: () async {
                            await service.restoreFromTrash(d.id);
                          },
                        ),
                        IconButton(
                          tooltip: 'Supprimer définitivement',
                          icon: const Icon(Icons.delete_forever, color: Colors.red),
                          onPressed: () => d.reference.delete(),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            );
          },
        ),
      ),
    );
  }
}
