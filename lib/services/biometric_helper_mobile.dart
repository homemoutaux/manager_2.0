import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import 'pin_helper.dart';
import 'security_settings_service.dart';

class BiometricHelperImpl {
  static final _auth = LocalAuthentication();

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

    try {
      final canCheck = await _auth.canCheckBiometrics;
      if (canCheck) {
        final success = await _auth.authenticate(
          localizedReason: 'Veuillez vous authentifier',
          options: const AuthenticationOptions(biometricOnly: true),
        );
        if (success) return true;
      }
    } catch (_) {
      // Ignore
    }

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