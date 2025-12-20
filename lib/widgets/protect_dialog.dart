// lib/widgets/protect_dialog.dart
import 'package:flutter/material.dart';
import '../services/pin_helper.dart';
import '../services/security_settings_service.dart';

/// Fenêtre de dialogue pour choisir la protection d’un dossier / rubrique / page
/// La clé `entityKey` doit être cohérente avec ta logique (ex: 'rub:collection/id' ou simplement '1','agenda', etc.)
class ProtectDialog extends StatefulWidget {
  final String entityKey; // exemple : "rub:1/abcdef" ou "1" ou "agenda"
  const ProtectDialog({super.key, required this.entityKey});

  @override
  State<ProtectDialog> createState() => _ProtectDialogState();
}

class _ProtectDialogState extends State<ProtectDialog> {
  String _method = ''; // '', 'pin', 'biometric'
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final m = await SecuritySettingsService.getAuthMethod(widget.entityKey);
    if (!mounted) return;
    setState(() {
      _method = m;
      _loading = false;
    });
  }

  Future<void> _save(String method) async {
    // Si on choisit PIN et qu’aucun PIN n’est configuré, propose d’en créer un
    if (method == 'pin') {
      final has = await PinHelper.hasPin(widget.entityKey);
      if (!has) {
        await PinHelper.setupPinDialog(context, widget.entityKey);
      }
    }

    // Pour la biométrie, on ne fait pas de pré-check ici ; l’accès sera contrôlé par tes wrappers
    await SecuritySettingsService.setAuthMethod(widget.entityKey, method);

    if (!mounted) return;
    Navigator.pop(context, true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Protection enregistrée')),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    return AlertDialog(
      title: const Text('Protection'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          RadioListTile<String>(
            title: const Text('Aucune protection'),
            value: '',
            groupValue: _method,
            onChanged: (m) => setState(() => _method = m ?? ''),
          ),
          RadioListTile<String>(
            title: const Text('Code PIN'),
            value: 'pin',
            groupValue: _method,
            onChanged: (m) => setState(() => _method = m ?? ''),
          ),
          RadioListTile<String>(
            title: const Text('Biométrie'),
            value: 'biometric',
            groupValue: _method,
            onChanged: (m) => setState(() => _method = m ?? ''),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Annuler'),
        ),
        ElevatedButton.icon(
          icon: const Icon(Icons.lock),
          label: const Text('Enregistrer'),
          onPressed: () => _save(_method),
        ),
      ],
    );
  }
}
