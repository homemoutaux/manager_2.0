import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/firestore_service.dart';

class ColorProvider with ChangeNotifier {
  Color _agendaColor = Colors.blue; // Couleur par défaut
  final FirestoreService firestoreService;

  ColorProvider({required this.firestoreService});

  Color get agendaColor => _agendaColor;

  // Conversion String ("#RRGGBB" ou "#AARRGGBB") <-> Color
  Color colorFromHex(String hex) {
    hex = hex.replaceFirst('#', '');
    if (hex.length == 6) {
      hex = 'FF$hex';
    }
    return Color(int.parse(hex, radix: 16));
  }

  String colorToHex(Color color) {
    return '#${color.value.toRadixString(16).padLeft(8, '0').toUpperCase()}';
  }

  Future<void> loadColor(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final savedHex = prefs.getString('agendaColor');

    if (savedHex != null) {
      _agendaColor = colorFromHex(savedHex);
    } else {
      // Essai de charger depuis Firestore
      final remoteHex = await firestoreService.getUserAgendaColor(userId);
      if (remoteHex != null) {
        _agendaColor = colorFromHex(remoteHex);
        await prefs.setString('agendaColor', remoteHex);
      }
    }

    notifyListeners();
  }

  Future<void> updateColor(String userId, Color newColor) async {
    _agendaColor = newColor;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    final hex = colorToHex(newColor);
    await prefs.setString('agendaColor', hex);

    await firestoreService.saveUserAgendaColor(userId, hex);
  }
}