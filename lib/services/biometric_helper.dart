// lib/services/biometric_helper.dart
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';

import '../services/security_settings_service.dart';
import 'pin_helper.dart';

class BiometricHelper {
  static final LocalAuthentication _auth = LocalAuthentication();

  static bool _biometryUnsupportedOnThisPlatform() {
    if (kIsWeb) return true;
    try {
      if (Platform.isWindows || Platform.isLinux) return true;
    } catch (_) {}
    return false;
  }

  static Future<bool> _tryBiometric(BuildContext context) async {
    if (_biometryUnsupportedOnThisPlatform()) return false;

    try {
      final canCheck = await _auth.canCheckBiometrics;
      final supported = await _auth.isDeviceSupported();
      if (!canCheck || !supported) return false;

      // Version la plus compatible de l'appel :
      final ok = await _auth.authenticate(
        localizedReason: 'Authentification requise',
        biometricOnly: true,
      );
      return ok;
    } on LocalAuthException catch (e) {
      debugPrint('Biometric LocalAuthException: ${e.code} | $e');
      return false;
    } catch (e) {
      debugPrint('Biometric error: $e');
      return false;
    }
  }

  /// Authentifie pour une section (biométrie ou code PIN)
  static Future<bool> authenticate({
    required BuildContext context,
    required String key,
    String? method,
    bool alwaysRequireAuth = false,
  }) async {
    if (!alwaysRequireAuth) {
      final secure = await SecuritySettingsService.isSecure(key);
      if (!secure) return true;
    }

    final actualMethod = method ?? await SecuritySettingsService.getAuthMethod(key);

    if (actualMethod == 'biometric') {
      final success = await _tryBiometric(context);
      if (success) return true;

      final hasPin = await PinHelper.hasPin(key);
      if (hasPin) {
        return await _askPinCode(context, key);
      }
      return false;
    } else if (actualMethod == 'pin') {
      return await _askPinCode(context, key);
    }

    // Si aucune méthode définie, ne pas bloquer
    return true;
  }

  static Future<bool> _askPinCode(BuildContext context, String key) async {
    final controller = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: const Text('Entrez votre code PIN'),
        content: TextField(
          controller: controller,
          obscureText: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            labelText: 'PIN',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () async {
              final entered = controller.text.trim();
              final correct = await PinHelper.checkPin(entered, key);
              Navigator.pop(context, correct);
            },
            child: const Text('Valider'),
          ),
        ],
      ),
    );

    return result ?? false;
  }

  static Future<void> setupPin({
    required BuildContext context,
    required String key,
  }) async {
    final controller1 = TextEditingController();
    final controller2 = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: const Text('Définir un code PIN'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: controller1,
              obscureText: true,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: 'Nouveau PIN',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller2,
              obscureText: true,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: 'Confirmer le PIN',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () {
              final pin1 = controller1.text.trim();
              final pin2 = controller2.text.trim();

              if (pin1.length < 4) {
                _showError(context, 'Le code PIN doit contenir au moins 4 chiffres.');
                return;
              }
              if (pin1 != pin2) {
                _showError(context, 'Les codes PIN ne correspondent pas.');
                return;
              }
              Navigator.pop(context, true);
            },
            child: const Text('Sauvegarder'),
          ),
        ],
      ),
    );

    if (ok == true) {
      await PinHelper.savePin(controller1.text.trim(), key);
    }
  }

  static void _showError(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }
}
