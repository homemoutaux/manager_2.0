import 'package:shared_preferences/shared_preferences.dart';

/// Gère la visibilité des icônes sur l'écran d'accueil.
/// true = icône masquée.
class HomeVisibilityService {
  static const String _prefix = 'home_hidden_';

  /// Définit si une icône doit être masquée (`hidden = true`)
  /// ou affichée (`hidden = false`) sur l'écran d'accueil.
  static Future<void> setHidden(String key, bool hidden) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('$_prefix$key', hidden);
  }

  /// Retourne `true` si l'icône doit être cachée sur l'écran d'accueil.
  static Future<bool> isHidden(String key) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('$_prefix$key') ?? false;
  }

  /// Charge l'état de visibilité pour une liste de clés.
  static Future<Map<String, bool>> loadAll(Iterable<String> keys) async {
    final prefs = await SharedPreferences.getInstance();
    final result = <String, bool>{};
    for (final k in keys) {
      result[k] = prefs.getBool('$_prefix$k') ?? false;
    }
    return result;
  }
}
