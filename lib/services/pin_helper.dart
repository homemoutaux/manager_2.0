import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PinHelper {
  static Future<void> savePin(String pin, String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('pin_$key', pin);
  }

  static Future<String?> getPin(String key) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('pin_$key');
  }

  static Future<bool> hasPin(String key) async {
    final pin = await getPin(key);
    return pin != null && pin.isNotEmpty;
  }

  static Future<bool> checkPin(String entered, String key) async {
    final saved = await getPin(key);
    return saved == entered;
  }

  /// Ouvre une boîte de dialogue pour demander le code PIN
  static Future<bool> checkPinDialog(BuildContext context, String key) async {
    final controller = TextEditingController();
    bool success = false;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: const Text('Code PIN requis'),
        content: TextField(
          controller: controller,
          obscureText: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Entrez votre code PIN',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
          ElevatedButton(
            onPressed: () async {
              final ok = await checkPin(controller.text.trim(), key);
              if (ok) {
                success = true;
                Navigator.pop(context);
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Code PIN incorrect')),
                );
              }
            },
            child: const Text('Valider'),
          ),
        ],
      ),
    );

    return success;
  }

  /// Permet de configurer un nouveau PIN
  static Future<void> setupPinDialog(BuildContext context, String key) async {
    final controller = TextEditingController();
    final confirm = TextEditingController();

    bool? result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: const Text('Définir un code PIN'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: controller,
              obscureText: true,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Nouveau PIN',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: confirm,
              obscureText: true,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Confirmer le PIN',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          ElevatedButton(
            onPressed: () {
              final pin1 = controller.text.trim();
              final pin2 = confirm.text.trim();

              if (pin1.length < 4) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Le PIN doit contenir au moins 4 chiffres.')),
                );
                return;
              }

              if (pin1 != pin2) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Les PIN ne correspondent pas.')),
                );
                return;
              }

              Navigator.pop(context, true);
            },
            child: const Text('Sauvegarder'),
          ),
        ],
      ),
    );

    if (result == true) {
      await savePin(controller.text.trim(), key);
    }
  }
}
