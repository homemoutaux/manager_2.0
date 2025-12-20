// lib/screens/archives_screen.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/firestore_service.dart';
import 'colors_customization_screen.dart';
import '../widgets/na_app_bar.dart';

class ArchivesScreen extends StatefulWidget {
  const ArchivesScreen({super.key});

  @override
  State<ArchivesScreen> createState() => _ArchivesScreenState();
}

class _ArchivesScreenState extends State<ArchivesScreen> {
  final FirestoreService _service = FirestoreService();

  Color pageColor = Colors.teal.shade700;
  Color textOnColor = Colors.white;

  @override
  void initState() {
    super.initState();
    _loadCustomColors();
  }

  Future<void> _loadCustomColors() async {
    final prefs = await SharedPreferences.getInstance();
    final sBg = prefs.getString('color_archives');
    final sTx = prefs.getString('textcolor_archives');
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
          focusKey: 'archives',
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
        title: 'Archives',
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
              .collection('archives')
              .orderBy('archivedAt', descending: true)
              .snapshots(),
          builder: (_, snapshot) {
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }

            final docs = snapshot.data!.docs;

            if (docs.isEmpty) {
              return Center(
                child: Text(
                  'Aucune archive',
                  style: TextStyle(color: textOnColor.withOpacity(0.85)),
                ),
              );
            }

            return ListView(
              children: docs.map((d) {
                final data = d.data() as Map<String, dynamic>;
                final title = (data['title'] ?? '').toString();
                final fromLabel = (data['fromLabel'] ?? '').toString().trim();
                final from = (data['from'] ?? '').toString().trim();
                final provenance = fromLabel.isNotEmpty ? fromLabel : (from.isNotEmpty ? from : 'inconnue');

                return Card(
                  margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  color: Colors.white,
                  child: ListTile(
                    title: Text(title.isEmpty ? '(Sans titre)' : title, style: const TextStyle(color: Colors.black)),
                    subtitle: Text('Provenance : $provenance', style: const TextStyle(color: Colors.black54)),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Restaurer',
                          icon: const Icon(Icons.restore, color: Colors.green),
                          onPressed: () async {
                            try {
                              await _service.restoreFromArchives(d.id);
                              if (!mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Restauré depuis les archives.')),
                              );
                            } catch (e) {
                              if (!mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Échec restauration: $e')),
                              );
                            }
                          },
                        ),
                        IconButton(
                          tooltip: 'Mettre à la corbeille',
                          icon: const Icon(Icons.delete, color: Colors.orange),
                          onPressed: () async {
                            try {
                              await _service.moveArchiveEntryToTrash(d.id);
                              if (!mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Déplacé dans la corbeille.')),
                              );
                            } catch (e) {
                              if (!mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Échec: $e')),
                              );
                            }
                          },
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
