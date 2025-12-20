// lib/screens/bloc_note_screen.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/note.dart';
import '../services/firestore_service.dart';
import '../widgets/na_app_bar.dart';
import 'colors_customization_screen.dart';
import 'bloc_note_archive_screen.dart';

// TODO: adapte cet import si le nom de ton écran d'accueil est différent.
import 'home_screen.dart';

class BlocNoteScreen extends StatefulWidget {
  const BlocNoteScreen({super.key});

  @override
  State<BlocNoteScreen> createState() => _BlocNoteScreenState();
}

class _BlocNoteScreenState extends State<BlocNoteScreen> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FirestoreService _firestoreService = FirestoreService();
  late final String _noteId;

  Color pageColor = const Color(0xFFB3E5FC);
  Color textOnColor = Colors.white;

  bool _saving = false;
  bool _hasLocalChanges = false;

  @override
  void initState() {
    super.initState();
    final user = FirebaseAuth.instance.currentUser;
    _noteId = 'bloc_note_${user?.uid ?? 'anonymous'}';
    _loadCustomColors();
    _loadNoteFromFirestore();

    _controller.addListener(() {
      _hasLocalChanges = true;
    });
  }

  Future<void> _loadCustomColors() async {
    final prefs = await SharedPreferences.getInstance();
    final sBg = prefs.getString('color_bloc_note');
    final sTx = prefs.getString('textcolor_bloc_note');
    setState(() {
      if (sBg != null) {
        try {
          pageColor = Color(int.parse(sBg));
        } catch (_) {}
      }
      if (sTx != null) {
        try {
          textOnColor = Color(int.parse(sTx));
        } catch (_) {}
      }
    });
  }

  Future<void> _openColorCustomization() async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ColorsCustomizationScreen(
          focusKey: 'bloc_note',
          currentColor: pageColor,
        ),
      ),
    );
    if (changed == true) await _loadCustomColors();
  }

  Future<void> _loadNoteFromFirestore() async {
    final note = await _firestoreService.getNoteById(_noteId);
    if (note != null && !note.deleted) {
      _controller.text = note.content;
      _controller.selection = TextSelection.fromPosition(
        TextPosition(offset: _controller.text.length),
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
        }
      });
    } else {
      _controller.clear();
    }
    _hasLocalChanges = false;
  }

  Future<void> _saveNoteToFirestore() async {
    if (_saving) return;
    final content = _controller.text;
    if (content.isEmpty) {
      // Note vide: on peut décider de ne rien sauvegarder
      return;
    }
    _saving = true;
    try {
      final note = Note(
        id: _noteId,
        title: 'Bloc Note',
        content: content,
        deleted: false,
      );
      await _firestoreService.addOrUpdateNote(note);
      _hasLocalChanges = false;
    } finally {
      _saving = false;
    }
  }

  Future<void> _archiveNote() async {
    final content = _controller.text.trim();
    if (content.isEmpty) return;

    final user = FirebaseAuth.instance.currentUser;

    await FirebaseFirestore.instance.collection('bloc_note_archives').add({
      'userId': user?.uid ?? 'anonymous',
      'content': content,
      'archivedAt': FieldValue.serverTimestamp(),
      'sourceNoteId': _noteId,
      'deleted': false,
    });

    await _firestoreService.softDeleteNote(_noteId);
    await _loadNoteFromFirestore();

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Note archivée.')),
    );
  }

  Future<void> _handleBack() async {
    // Ferme le clavier si ouvert
    FocusScope.of(context).unfocus();

    // Sauvegarde rapide si des changements existent
    if (_hasLocalChanges) {
      await _saveNoteToFirestore();
    }

    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      // Si aucun écran précédent : on renvoie vers l'accueil
      _navigateHome();
    }
  }

  void _navigateHome() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const HomeScreen()),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bgTop = pageColor.withOpacity(0.16);
    final bgBottom = pageColor.withOpacity(0.08);

    return PopScope(
      canPop: true,
      onPopInvoked: (didPop) async {
        if (didPop) return;
        await _handleBack();
      },
      child: Scaffold(
        appBar: NAAppBar(
          actions: [
            IconButton(
              tooltip: 'Archives bloc-note',
              icon: const Icon(Icons.archive_outlined),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BlocNoteArchivesScreen())),
            ),
          ],
          title: 'Bloc-Note',
          backgroundColor: pageColor,
          foregroundColor: textOnColor,
          onColorTap: _openColorCustomization,
          forceBack: true,        // on force l’affichage de la flèche
          onBack: _handleBack,    // back explicite (pop ou aller à l’accueil)
        ),
        body: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [bgTop, bgBottom],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          padding: const EdgeInsets.all(16.0),
          child: SingleChildScrollView(
            controller: _scrollController,
            reverse: false,
            child: TextField(
              controller: _controller,
              maxLines: null,
              autofocus: true,
              style: const TextStyle(fontSize: 20, color: Colors.black87, height: 1.4),
              decoration: const InputDecoration.collapsed(
                hintText: 'Note rapide...',
                hintStyle: TextStyle(color: Colors.black45),
              ),
              onChanged: (_) async {
                // autosave léger (anti-perte)
                if (!_saving) {
                  await _saveNoteToFirestore();
                }
              },
            ),
          ),
        ),
        floatingActionButton: FloatingActionButton(
          backgroundColor: pageColor,
          onPressed: _archiveNote,
          child: Icon(Icons.archive, color: textOnColor),
        ),
      ),
    );
  }
}
