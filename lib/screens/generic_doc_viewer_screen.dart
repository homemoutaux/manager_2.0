import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'rubriques_list_page.dart';

class GenericDocViewerScreen extends StatefulWidget {
  /// Chemin de collection Firestore :
  /// - Ex: '1' + docId (rubrique)
  /// - Ex: 'notes/<rubriqueId>/items' + docId (item)
  final String collection;
  final String docId;

  /// Permet un affichage instantané en attendant le stream Firestore.
  final Map<String, dynamic>? initialData;

  /// (optionnel) Titre préféré (ex: depuis la recherche)
  final String? title;

  /// (optionnel) Extrait surligné (depuis la recherche)
  final String? snippetFromSearch;

  /// (optionnel) Action pour rouvrir le classeur parent
  final VoidCallback? openClasseur;

  const GenericDocViewerScreen({
    super.key,
    required this.collection,
    required this.docId,
    this.initialData,
    this.title,
    this.snippetFromSearch,
    this.openClasseur,
  });

  @override
  State<GenericDocViewerScreen> createState() => _GenericDocViewerScreenState();
}

class _GenericDocViewerScreenState extends State<GenericDocViewerScreen> {
  bool _obscure = true;

  Color? _resolvedColor;
  bool _loadingColor = true;

  String get _topCollection {
    // prend le 1er segment avant un éventuel '/.../items'
    final parts = widget.collection.split('/');
    return parts.first;
  }

  (String label, Color color) _metaFor(String coll) {
    switch (coll) {
      case '1':
        return ('1', Colors.orange);
      case '2':
        return ('2', Colors.orange);
      case '3':
        return ('3', Colors.green);
      case '6':
        return ('6', Colors.blue);
      case '4':
        return ('4', Colors.teal);
      case '7':
        return ('7', Colors.purple);
      case '5':
        return ('5', Colors.brown);
      default:
        return (coll, Colors.grey);
    }
  }

  @override
  void initState() {
    super.initState();
    _loadPageColor();
  }

  Future<void> _loadPageColor() async {
    final (label, defaultColor) = _metaFor(_topCollection);
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('color_$_topCollection');
      Color color = defaultColor;
      if (raw != null) {
        try {
          color = Color(int.parse(raw));
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _resolvedColor = color;
        _loadingColor = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _resolvedColor = defaultColor;
        _loadingColor = false;
      });
    }
  }

  String _bestTitle(Map<String, dynamic> data) {
    for (final k in const ['title', 'label', 'name', 'site', 'compte', 'intitule']) {
      final v = data[k];
      if (v is String && v.trim().isNotEmpty) return v.trim();
    }
    // fallback : soit un titre fourni (recherche), soit l'id
    return widget.title ?? widget.docId;
  }

  String? _getString(Map<String, dynamic> data, List<String> keys) {
    for (final k in keys) {
      final v = data[k];
      if (v is String && v.trim().isNotEmpty) return v.trim();
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    if (_loadingColor) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final (label, _) = _metaFor(_topCollection);
    final baseColor = _resolvedColor!;

    // Référence Firestore (collection peut être un path '.../items')
    final ref = FirebaseFirestore.instance.collection(widget.collection).doc(widget.docId);

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: ref.snapshots(),
      builder: (context, snap) {
        Map<String, dynamic>? data = widget.initialData;
        if (snap.hasData && snap.data?.data() != null) {
          data = snap.data!.data();
        }

        final title = data == null ? (widget.title ?? widget.docId) : _bestTitle(data);
        final isPwd = _topCollection == '2';

        final body = data == null
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(24.0),
                  child: CircularProgressIndicator(),
                ),
              )
            : _buildContent(context, data, isPwd);

        return Scaffold(
          appBar: AppBar(
            backgroundColor: baseColor,
            title: Text(title),
            actions: [
              if (widget.openClasseur != null)
                IconButton(
                  tooltip: 'Ouvrir le classeur',
                  icon: const Icon(Icons.folder_open, color: Colors.white),
                  onPressed: widget.openClasseur,
                ),
            ],
          ),
          body: body,
        );
      },
    );
  }

  Widget _buildContent(BuildContext context, Map<String, dynamic> data, bool isPwd) {
    final username = _getString(data, const ['username', 'login', 'identifiant', 'user']);
    final password = _getString(data, const ['password', 'mdp', 'pass']);
    final url = _getString(data, const ['url', 'link', 'site_url']);
    final note = _getString(data, const ['note', 'content', 'texte', 'text', 'description', 'observations']);

    final tiles = <Widget>[];

    // 1) Section "mots de passe"
    if (isPwd || username != null || password != null || url != null) {
      tiles.add(const _SectionHeader('Informations'));
      if (username != null) {
        tiles.add(_KvTile(
          label: 'Identifiant',
          value: username,
          onCopy: () => _copy(username),
        ));
      }
      if (password != null) {
        tiles.add(_PasswordTile(
          label: 'Mot de passe',
          value: password,
          obscure: _obscure,
          onToggle: () => setState(() => _obscure = !_obscure),
          onCopy: () => _copy(password),
        ));
      }
      if (url != null) {
        tiles.add(_KvTile(
          label: 'URL',
          value: url,
          onCopy: () => _copy(url),
        ));
      }
    }

    // 2) Note / contenu
    if (note != null) {
      tiles.add(const _SectionHeader('Contenu'));
      tiles.add(_NoteTile(text: note));
    }

    // 3) Autres champs texte
    final extras = <String, String>{};
    data.forEach((k, v) {
      if (v == null) return;
      if (v is String && v.trim().isNotEmpty) {
        if ([
          'title',
          'label',
          'name',
          'site',
          'compte',
          'intitule',
          'username',
          'login',
          'identifiant',
          'user',
          'password',
          'mdp',
          'pass',
          'url',
          'link',
          'site_url',
          'note',
          'content',
          'texte',
          'text',
          'description',
          'observations'
        ].contains(k)) return;
        extras[k] = v.trim();
      }
    });
    if (extras.isNotEmpty) {
      tiles.add(const _SectionHeader('Champs'));
      extras.forEach((k, v) {
        tiles.add(_KvTile(label: k, value: v, onCopy: () => _copy(v)));
      });
    }

    // 4) Snippet de la recherche (si fourni)
    if (widget.snippetFromSearch != null && widget.snippetFromSearch!.trim().isNotEmpty) {
      tiles.insertAll(0, [
        const _SectionHeader('Extrait de la recherche'),
        _NoteTile(text: widget.snippetFromSearch!.trim()),
      ]);
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
      children: tiles,
    );
  }

  Future<void> _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Copié dans le presse-papiers')),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String text;
  const _SectionHeader(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
      child: Text(
        text.toUpperCase(),
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.secondary,
            ),
      ),
    );
  }
}

class _KvTile extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback? onCopy;

  const _KvTile({
    required this.label,
    required this.value,
    this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(value),
        trailing: onCopy == null
            ? null
            : IconButton(
                tooltip: 'Copier',
                icon: const Icon(Icons.copy),
                onPressed: onCopy,
              ),
      ),
    );
  }
}

class _PasswordTile extends StatelessWidget {
  final String label;
  final String value;
  final bool obscure;
  final VoidCallback onToggle;
  final VoidCallback onCopy;

  const _PasswordTile({
    required this.label,
    required this.value,
    required this.obscure,
    required this.onToggle,
    required this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    final displayed = obscure ? '●●●●●●●●' : value;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: SelectableText(displayed),
        trailing: Wrap(
          spacing: 6,
          children: [
            IconButton(
              tooltip: obscure ? 'Afficher' : 'Masquer',
              icon: Icon(obscure ? Icons.visibility : Icons.visibility_off),
              onPressed: onToggle,
            ),
            IconButton(
              tooltip: 'Copier',
              icon: const Icon(Icons.copy),
              onPressed: onCopy,
            ),
          ],
        ),
      ),
    );
  }
}

class _NoteTile extends StatelessWidget {
  final String text;
  const _NoteTile({required this.text});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: SelectableText(text),
      ),
    );
  }
}
