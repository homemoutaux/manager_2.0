// lib/screens/settings_screen.dart
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:file_picker/file_picker.dart';

import '../services/security_settings_service.dart';
import '../services/local_backup_service.dart';
import '../services/firestore_service.dart';
import '../services/biometric_helper.dart';
import '../services/home_visibility_service.dart';
import '../services/pin_helper.dart';

import 'gestion_salaries_screen.dart';

// Import du module assistant (pour l'import CSV local)
import '../assistant_manager_module.dart';

import '../widgets/protect_dialog.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  // Sécurité des paramètres
  bool _lockSettings = false;
  String _authMethod = ''; // '', 'biometric', 'pin'

  // Identité / e-mail de l'émetteur
  String _lastName = '';
  String _firstName = '';
  String _role = '';
  String _email = '';

  final LocalBackupService _backupService = LocalBackupService();

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final p = await SharedPreferences.getInstance();

    // Méthode réellement utilisée par SecuritySettingsService pour "settings"
    final storedMethod =
        await SecuritySettingsService.getAuthMethod('settings');

    setState(() {
      // Identité / mail
      _lastName = p.getString('user_last_name') ?? '';
      _firstName = p.getString('user_first_name') ?? '';
      _role = p.getString('user_role') ?? '';
      _email = p.getString('user_email') ?? '';

      if (storedMethod.isNotEmpty) {
        // Source de vérité : SecuritySettingsService
        _authMethod = storedMethod;
        _lockSettings = storedMethod == 'biometric' || storedMethod == 'pin';
      } else {
        // Fallback : anciens champs de préférences si existants
        _lockSettings = p.getBool('settings_lock_enabled') ?? false;
        _authMethod = p.getString('settings_auth_method') ?? '';
      }
    });
  }

  Future<void> _savePrefs() async {
    final p = await SharedPreferences.getInstance();

    // 1) Si on veut protéger par PIN, vérifier qu'un PIN existe,
    //    sinon proposer d'en définir un maintenant.
    if (_lockSettings && _authMethod == 'pin') {
      bool hasPin = await PinHelper.hasPin('settings');
      if (!hasPin) {
        // On propose à l'utilisateur de définir son PIN maintenant
        await BiometricHelper.setupPin(
          context: context,
          key: 'settings',
        );

        // Re-vérifier après la boîte de dialogue
        hasPin = await PinHelper.hasPin('settings');
        if (!hasPin) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Aucun code PIN défini. '
                'La protection par code PIN n\'a pas été activée.',
              ),
            ),
          );
          return; // On n’enregistre pas une config invalide
        }
      }
    }

    // 2) Sauvegarde des prefs locales (identité + options UI)
    await p.setBool('settings_lock_enabled', _lockSettings);
    await p.setString('settings_auth_method', _authMethod);

    await p.setString('user_last_name', _lastName.trim());
    await p.setString('user_first_name', _firstName.trim());
    await p.setString('user_role', _role.trim());
    await p.setString('user_email', _email.trim());

    // 3) Mettre à jour SecuritySettingsService (utilisé par HomeScreen)
    final methodToSave =
        (!_lockSettings || _authMethod.isEmpty) ? '' : _authMethod;
    await SecuritySettingsService.setSettingsProtected(methodToSave);

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Sauvegarde des paramètres terminée.')),
    );
  }

  /// Sauvegarde JSON locale : on laisse l'utilisateur choisir le dossier.
  Future<void> _backupManual() async {
    try {
      final dir = await FilePicker.platform.getDirectoryPath();
      if (dir == null) return; // annulé

      await _backupService.exportManualBackup('', directoryPath: dir);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Sauvegarde créée dans : $dir')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur de sauvegarde : $e')),
      );
    }
  }

  /// Restauration JSON : l'utilisateur choisit le fichier .json.
  Future<void> _restoreFromFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
      );

      if (result == null || result.files.single.path == null) return;
      final path = result.files.single.path!;

      await _backupService.importManualBackupFromFile(path);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Restauration terminée.')),
      );

      // Recharger les prefs locales en mémoire
      await _loadPrefs();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur de restauration : $e')),
      );
    }
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(
        title,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Paramètres'),
        actions: [
          IconButton(
            icon: const Icon(Icons.save),
            tooltip: 'Enregistrer les paramètres',
            onPressed: _savePrefs,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // --- Identité / e-mail émetteur
          _sectionTitle('Identité / e-mail de l\'émetteur'),
          TextField(
            decoration: const InputDecoration(
              labelText: 'Nom',
              border: OutlineInputBorder(),
            ),
            controller: TextEditingController(text: _lastName),
            onChanged: (v) => _lastName = v,
          ),
          const SizedBox(height: 8),
          TextField(
            decoration: const InputDecoration(
              labelText: 'Prénom',
              border: OutlineInputBorder(),
            ),
            controller: TextEditingController(text: _firstName),
            onChanged: (v) => _firstName = v,
          ),
          const SizedBox(height: 8),
          TextField(
            decoration: const InputDecoration(
              labelText: 'Fonction / poste',
              border: OutlineInputBorder(),
            ),
            controller: TextEditingController(text: _role),
            onChanged: (v) => _role = v,
          ),
          const SizedBox(height: 8),
          TextField(
            decoration: const InputDecoration(
              labelText: 'Adresse e-mail',
              hintText: 'ex: prenom.nom@domaine.com',
              border: OutlineInputBorder(),
            ),
            keyboardType: TextInputType.emailAddress,
            controller: TextEditingController(text: _email),
            onChanged: (v) => _email = v,
          ),

          const SizedBox(height: 24),
          const Divider(),
          const Text(
            'Pages protégées',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const _RootPagesProtection(),

          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 8),

          _sectionTitle('Autres icônes de l\'accueil'),
          const _ExtraHomeIconsVisibility(),

          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 8),

          // --- Sécurité des paramètres
          _sectionTitle('Sécurité'),
          SwitchListTile(
            title: const Text('Protéger l\'accès aux paramètres'),
            value: _lockSettings,
            onChanged: (v) => setState(() => _lockSettings = v),
          ),
          const SizedBox(height: 12),
          if (_lockSettings) ...[
            DropdownButtonFormField<String>(
              value: _authMethod.isEmpty ? null : _authMethod,
              decoration: const InputDecoration(
                labelText: 'Méthode d’authentification',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(
                  value: '',
                  child: Text('Aucune (non sécurisé)'),
                ),
                DropdownMenuItem(
                  value: 'biometric',
                  child: Text('Biométrie'),
                ),
                DropdownMenuItem(
                  value: 'pin',
                  child: Text('Code PIN'),
                ),
              ],
              onChanged: (v) => setState(() => _authMethod = v ?? ''),
            ),
            const SizedBox(height: 8),
            if (_authMethod == 'pin')
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () {
                    BiometricHelper.setupPin(
                      context: context,
                      key: 'settings',
                    );
                  },
                  child: const Text('Configurer PIN'),
                ),
              ),
          ],

          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 12),

          // --- Gestion des salariés
          _sectionTitle('RH / Salariés'),
          ListTile(
            leading: const Icon(Icons.people_alt_rounded),
            title: const Text('Gestion des salariés'),
            subtitle: const Text(
              'Ajouter / modifier la liste des salariés utilisée dans les formulaires',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const GestionSalariesScreen(),
                ),
              );
            },
          ),

          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 12),

          // --- Sauvegarde / Restauration
          _sectionTitle('Données locales'),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _backupManual,
                  icon: const Icon(Icons.save_alt),
                  label: const Text('Sauvegarde (JSON)'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _restoreFromFile,
                  icon: const Icon(Icons.restore),
                  label: const Text('Restaurer depuis JSON'),
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),
          ListTile(
            leading: const Icon(Icons.file_upload_outlined),
            title: const Text('Importer CSV – Coach managérial'),
            subtitle: const Text('Stockage local (SQLite), pas de Firestore'),
            onTap: () async {
              await CsvImporter.importFromPicker(context);
            },
          ),

          const SizedBox(height: 32),
        ],
      ),
    );
  }
}

/// ---------------------------------------------------------------------------
///  PAGES PROTÉGÉES 1..10 AVEC LABELS + VISIBILITÉ SUR L’ACCUEIL
/// ---------------------------------------------------------------------------

class _RootPagesProtection extends StatefulWidget {
  const _RootPagesProtection();

  @override
  State<_RootPagesProtection> createState() => _RootPagesProtectionState();
}

class _RootPagesProtectionState extends State<_RootPagesProtection> {
  final Map<String, String> _labels = {};
  final Map<String, bool> _locked = {};
  final Map<String, bool> _hidden = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      // 1) Charger les labels depuis Firestore
      final pages = await FirestoreService().fixedPages1to10WithLabels();
      for (final p in pages) {
        final id = p['id'] ?? '';
        final lbl = (p['label'] ?? '').toString().trim();
        if (id.isEmpty) continue;
        _labels[id] = lbl.isNotEmpty ? lbl : 'Page $id';
      }

      // 2) Pour chaque page 1..10, vérifier si une protection est active
      for (int i = 1; i <= 10; i++) {
        final key = '$i';
        final requires =
            await SecuritySettingsService.requiresAuthentication(key);
        _locked[key] = requires;

        final hidden = await HomeVisibilityService.isHidden(key);
        _hidden[key] = hidden;
      }
    } catch (_) {
      // Fallback : labels génériques + protections/visibilité depuis la config locale
      for (int i = 1; i <= 10; i++) {
        final key = '$i';
        _labels[key] = 'Page $key';
        final requires =
            await SecuritySettingsService.requiresAuthentication(key);
        _locked[key] = requires;

        final hidden = await HomeVisibilityService.isHidden(key);
        _hidden[key] = hidden;
      }
    }

    if (!mounted) return;
    setState(() => _loading = false);
  }

  Future<void> _toggleHidden(String key, bool hidden) async {
    setState(() {
      _hidden[key] = hidden;
    });
    await HomeVisibilityService.setHidden(key, hidden);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    return Column(
      children: List.generate(10, (index) {
        final id = '${index + 1}';
        final label = _labels[id] ?? 'Page $id';
        final isLocked = _locked[id] ?? false;
        final isHidden = _hidden[id] ?? false;

        return Card(
          margin: const EdgeInsets.symmetric(vertical: 4),
          child: ListTile(
            leading: Icon(
              isLocked ? Icons.lock_rounded : Icons.lock_open_rounded,
              color: isLocked ? Colors.redAccent : Colors.grey,
            ),
            title: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Clé de protection : "$id"'),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: const Text(
                        'Afficher sur l\'accueil',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Switch(
                      value: !isHidden,
                      onChanged: (v) => _toggleHidden(id, !v),
                    ),
                  ],
                ),
              ],
            ),
            isThreeLine: true,
            trailing: TextButton.icon(
              icon: const Icon(Icons.security),
              label: const Text('Configurer'),
              onPressed: () async {
                await showDialog(
                  context: context,
                  builder: (_) => ProtectDialog(entityKey: id),
                );

                final requires =
                    await SecuritySettingsService.requiresAuthentication(id);
                if (!mounted) return;
                setState(() {
                  _locked[id] = requires;
                });
              },
            ),
          ),
        );
      }),
    );
  }
}

class _ExtraHomeIconsVisibility extends StatefulWidget {
  const _ExtraHomeIconsVisibility();

  @override
  State<_ExtraHomeIconsVisibility> createState() =>
      _ExtraHomeIconsVisibilityState();
}

class _ExtraHomeIconsVisibilityState extends State<_ExtraHomeIconsVisibility> {
  final Map<String, bool> _hidden = {};
  bool _loading = true;

  static const List<Map<String, String>> _items = [
    {'key': 'agenda', 'label': 'Agenda'},
    {'key': 'bloc_note', 'label': 'Bloc-note unifié'},
    {'key': 'tasks', 'label': 'Tasks (IA manager)'},
    {'key': 'priorities', 'label': 'Priorités'},
    {'key': 'archives', 'label': 'Archives'},
    {'key': 'search', 'label': 'Recherche globale'},
    {'key': 'trash', 'label': 'Corbeille'},
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final map = <String, bool>{};
    for (final item in _items) {
      final key = item['key']!;
      map[key] = await HomeVisibilityService.isHidden(key);
    }
    if (!mounted) return;
    setState(() {
      _hidden
        ..clear()
        ..addAll(map);
      _loading = false;
    });
  }

  Future<void> _toggle(String key, bool hidden) async {
    setState(() {
      _hidden[key] = hidden;
    });
    await HomeVisibilityService.setHidden(key, hidden);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    return Column(
      children: _items.map((item) {
        final key = item['key']!;
        final label = item['label']!;
        final isHidden = _hidden[key] ?? false;

        return SwitchListTile(
          title: Text(label),
          subtitle: Text('Icône "$label" sur l\'écran d\'accueil'),
          value: !isHidden,
          onChanged: (v) => _toggle(key, !v),
        );
      }).toList(),
    );
  }
}
