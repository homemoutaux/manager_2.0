import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ColorSettingsScreen extends StatefulWidget {
  const ColorSettingsScreen({super.key});

  @override
  State<ColorSettingsScreen> createState() => _ColorSettingsScreenState();
}

class _ColorSettingsScreenState extends State<ColorSettingsScreen> {
  final Map<String, String> sectionLabels = {
    '5': '5',
    '1': '1',
    '2': '2',
    'agenda': 'Agenda',
    'priorities': 'Priorités',
    'archives': 'Archives',
    'trash': 'Corbeille',
  };

  final Map<String, Color> sectionColors = {
    '5': const Color(0xFF64B5F6),
    '1': const Color(0xFFBA68C8),
    '2': const Color(0xFF4DB6AC),
    'agenda': const Color(0xFF4FC3F7),
    'priorities': Colors.red,
    'archives': Colors.grey,
    'trash': Colors.black,
  };

  @override
  void initState() {
    super.initState();
    _loadColors();
  }

  Future<void> _loadColors() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      sectionColors.forEach((key, value) {
        final saved = prefs.getInt('color_$key');
        if (saved != null) {
          sectionColors[key] = Color(saved);
        }
      });
    });
  }

  Future<void> _saveColor(String key, Color color) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('color_$key', color.value);
    setState(() {
      sectionColors[key] = color;
    });
  }

  Future<void> _pickColor(String key) async {
    final Color? picked = await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Choisir une couleur pour ${sectionLabels[key]}'),
        content: SingleChildScrollView(
          child: BlockPicker(
            pickerColor: sectionColors[key]!,
            onColorChanged: (color) => Navigator.of(context).pop(color),
          ),
        ),
      ),
    );

    if (picked != null) {
      _saveColor(key, picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Personnalisation des couleurs'),
      ),
      body: ListView(
        children: sectionColors.keys.map((key) {
          return ListTile(
            title: Text(sectionLabels[key]!),
            trailing: Container(
              width: 30,
              height: 30,
              color: sectionColors[key],
            ),
            onTap: () => _pickColor(key),
          );
        }).toList(),
      ),
    );
  }
}