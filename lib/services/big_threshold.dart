import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Seuil global "grosses dépenses", partagé entre les écrans.
/// - value.value == 0  => seuil désactivé
/// - value.value > 0   => exclure les dépenses strictement supérieures à ce seuil
class BigThreshold {
  BigThreshold._();
  static final BigThreshold I = BigThreshold._();

  static const String _prefsKey = 'global_big_threshold_value';

  /// Notifie les écrans quand le seuil change.
  /// Accès: BigThreshold.I.value.value  (double)
  final ValueNotifier<double> value = ValueNotifier<double>(0);

  /// Charge la valeur persistée (à appeler une fois au démarrage, ou
  /// laisser le 1er écran qui l’utilise l’appeler).
  Future<void> load() async {
    final sp = await SharedPreferences.getInstance();
    value.value = sp.getDouble(_prefsKey) ?? 0.0;
  }

  /// Modifie + persiste le seuil (0 => désactivé).
  Future<void> set(double v) async {
    value.value = v;
    final sp = await SharedPreferences.getInstance();
    await sp.setDouble(_prefsKey, v);
  }
}