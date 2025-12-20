import 'package:flutter/material.dart';
import 'biometric_helper.dart';
import 'pin_helper.dart';
import 'security_settings_service.dart';

/// Service centralisé pour la sécurité des rubriques et éléments.
/// Il gère les vérifications biométriques / PIN et la logique d'autorisation.
class SecurityService {
  static final SecurityService instance = SecurityService._internal();
  SecurityService._internal();

  /// Vérifie que l'entité [key] est déverrouillée avant d'accéder à son contenu.
  /// [key] doit être de la forme 'rub:collection/id' ou 'ent:collection/id/subid'
  Future<bool> ensureUnlocked(BuildContext context, String key) async {
    final secure = await SecuritySettingsService.isSecure(key);
    if (!secure) return true;

    final method = await SecuritySettingsService.getAuthMethod(key);

    bool authenticated = false;

    if (method == 'biometric') {
      authenticated = await BiometricHelper.authenticate(
        context: context,
        key: key,
      );
    } else if (method == 'pin') {
      authenticated = await PinHelper.checkPinDialog(context, key);
    }

    if (!authenticated && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('🔒 Accès refusé — authentification requise.')),
      );
    }

    return authenticated;
  }

  /// Force la configuration de la protection sur une rubrique / élément
  Future<void> setupProtection(
    BuildContext context,
    String key,
    String mode,
  ) async {
    await SecuritySettingsService.setAuthMethod(key, mode);

    if (mode == 'pin') {
      await PinHelper.setupPinDialog(context, key);
    }
  }
}
