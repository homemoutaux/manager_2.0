// lib/services/glossary_resolver.dart
// Charge un glossaire (acronymes & notions) depuis assets/glossaire_notions_manager.csv
// et permet de récupérer les définitions pertinentes pour un texte donné.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

class GlossaryEntry {
  final String terme;
  final String type;
  final String definitionSimple;
  final String exemplePourManager;

  GlossaryEntry({
    required this.terme,
    required this.type,
    required this.definitionSimple,
    required this.exemplePourManager,
  });
}

class GlossaryResolver {
  GlossaryResolver._();
  static final GlossaryResolver instance = GlossaryResolver._();

  List<GlossaryEntry>? _cache;

  Future<void> _ensureLoaded({String assetPath = 'assets/glossaire_notions_manager.csv'}) async {
    if (_cache != null) return;
    final raw = await rootBundle.loadString(assetPath);
    final lines = const LineSplitter().convert(raw);
    if (lines.isEmpty) {
      _cache = <GlossaryEntry>[];
      return;
    }

    final result = <GlossaryEntry>[];

    // Première ligne = en-tête
    for (var i = 1; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) continue;
      final parts = line.split(';');
      if (parts.isEmpty) continue;

      String _col(int idx) => (idx >= 0 && idx < parts.length) ? parts[idx].trim() : '';

      final terme = _col(0);
      if (terme.isEmpty) continue;

      result.add(
        GlossaryEntry(
          terme: terme,
          type: _col(1),
          definitionSimple: _col(2),
          exemplePourManager: _col(3),
        ),
      );
    }

    _cache = result;
  }

  /// Retourne les entrées du glossaire dont le terme apparaît dans [text].
  /// On fait une recherche insensible à la casse.
  Future<List<GlossaryEntry>> entriesForText(String text) async {
    await _ensureLoaded();
    final cache = _cache ?? const <GlossaryEntry>[];
    if (text.trim().isEmpty || cache.isEmpty) return const <GlossaryEntry>[];

    final lower = text.toLowerCase();

    bool _containsTerm(GlossaryEntry e) {
      final t = e.terme.toLowerCase().trim();
      if (t.isEmpty) return false;

      // Pour les acronymes courts (RH, CSE…), on cherche avec des séparateurs simples
      if (t.length <= 4 && RegExp(r'^[a-z0-9]+$', unicode: true).hasMatch(t)) {
        final pattern = RegExp('\\b' + RegExp.escape(t) + '\\b', caseSensitive: false, unicode: true);
        return pattern.hasMatch(lower);
      }

      // Sinon, simple contient
      return lower.contains(t);
    }

    final matches = <GlossaryEntry>[];
    for (final e in cache) {
      if (_containsTerm(e)) {
        matches.add(e);
      }
    }

    // On enlève les doublons par terme
    final seen = <String>{};
    final dedup = <GlossaryEntry>[];
    for (final e in matches) {
      final key = e.terme.toLowerCase();
      if (seen.add(key)) {
        dedup.add(e);
      }
    }
    return dedup;
  }
}
