import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Source de vérité pour le mode d’affichage global.
///
/// - 0 = "couleurs chatoyantes" (tiles)
/// - 1 = "Windows explorateur" (explorer)
///
/// Stocké dans SharedPreferences sous la clé `homeLayoutMode`.
class LayoutModeProvider extends ChangeNotifier {
  static const String prefsKey = 'homeLayoutMode';

  int _modeIndex = 0;
  bool _loaded = false;

  int get modeIndex => _modeIndex;
  bool get isExplorer => _modeIndex == 1;
  bool get isLoaded => _loaded;

  /// Charge depuis SharedPreferences (appel non bloquant).
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _modeIndex = prefs.getInt(prefsKey) ?? 0;
    } catch (_) {
      _modeIndex = 0;
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> setModeIndex(int newIndex) async {
    if (newIndex < 0) newIndex = 0;
    if (newIndex > 1) newIndex = 1;
    if (_modeIndex == newIndex && _loaded) return;
    _modeIndex = newIndex;
    _loaded = true;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(prefsKey, _modeIndex);
    } catch (_) {
      // ignore
    }
  }

  Future<void> toggle() => setModeIndex(isExplorer ? 0 : 1);
}
