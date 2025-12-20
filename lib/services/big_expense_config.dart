import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Gestion simple et persistance du seuil "Big Dépenses"
class BigExpenseConfig {
  static const _kKey = 'big_expense_threshold_eur';
  static const _default = 500.0;

  static double _value = _default;
  static final ValueNotifier<double> thresholdNotifier = ValueNotifier<double>(_default);

  static double get value => _value;

  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    _value = p.getDouble(_kKey) ?? _default;
    thresholdNotifier.value = _value;
  }

  static Future<void> set(double v) async {
    _value = v;
    thresholdNotifier.value = v;
    final p = await SharedPreferences.getInstance();
    await p.setDouble(_kKey, v);
  }

  static bool isBig(double amount) {
    // On compare la valeur absolue au cas où certains montants seraient négatifs.
    return amount.abs() >= _value;
  }
}