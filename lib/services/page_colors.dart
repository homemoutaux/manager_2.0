import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PageColors {
  /// Couleurs par défaut pour chaque page simple
  static const Map<String, Color> defaults = {
    'archives': Colors.teal,
    'trash': Colors.teal,
    'agenda': Colors.purple,
    'priorities': Colors.purple,
    'bloc_note': Colors.pinkAccent,
    'bloc_note_archives': Colors.pinkAccent,
    'tasks': Colors.green,
  };

  static Future<Color> load(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final s = prefs.getString('color_$key');
    if (s != null) {
      try { return Color(int.parse(s)); } catch (_) {}
    }
    return defaults[key] ?? Colors.blue;
  }
}
