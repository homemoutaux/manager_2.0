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

  static Future<bool> checkPin(String entered, String key) async {
    final saved = await getPin(key);
    return saved == entered;
  }
}
biometric_helper.dart
dart
Copier
Modifier
import 'package:flutter/material.dart';
import 'pin_helper.dart';
import 'security_settings_service.dart';

class BiometricHelper {
  static Future<bool> authenticate({
    required BuildContext context,
    required String key,
  }) async {
    final secure = await SecuritySettingsService.isSecure(key);
    if (!secure) return true;

    final method = await SecuritySettingsService.getAuthMethod(key);
    if (method == 'pin') {
      return _askPinCode(context, key);
    }

    // Web n'a pas de biométrie -> PIN seulement
    return _askPinCode(context, key);
  }

  static Future<bool> _askPinCode(BuildContext context, String key) async {
    final controller = TextEditingController();
    bool success = false;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: const Text('Code PIN requis'),
        content: Text(
          '⚠️ Sur le Web cette protection est purement cosmétique.',
          style: const TextStyle(fontSize: 12, color: Colors.red),
        ),
        actions: [
          TextField(
            controller: controller,
            obscureText: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Entrez votre code PIN',
              border: OutlineInputBorder(),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () async {
              final entered = controller.text.trim();
              final isCorrect = await PinHelper.checkPin(entered, key);
              if (isCorrect) {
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

  static Future<void> setupPin({
    required BuildContext context,
    required String key,
  }) async {
    final controller = TextEditingController();

    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Définir le code PIN'),
        content: TextField(
          controller: controller,
          obscureText: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Nouveau code PIN',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () async {
              final newPin = controller.text.trim();
              if (newPin.isNotEmpty) {
                await PinHelper.savePin(newPin, key);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Code PIN enregistré')),
                );
              }
              Navigator.pop(context);
            },
            child: const Text('Sauvegarder'),
          ),
        ],
      ),
    );
  }
}