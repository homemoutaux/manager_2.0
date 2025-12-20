import 'dart:convert';
import 'package:flutter/services.dart';

class LibelleCategory {
  final List<String> aliases; // normalisés (minuscules, sans accents)
  final String cat1;
  final String cat2;
  final String cat3;
  final String cat4;

  LibelleCategory({
    required this.aliases,
    required this.cat1,
    required this.cat2,
    required this.cat3,
    required this.cat4,
  });

  static String _normalize(String s) {
    final lower = s.toLowerCase();
    const from = 'àáâäãåæçèéêëìíîïñòóôöõœùúûüýÿ';
    const to   = 'aaaaaaaceeeeiiiinoooooeuuuu yy';
    var out = lower;
    for (var i = 0; i < from.length; i++) {
      out = out.replaceAll(from[i], to[i]);
    }
    out = out.replaceAll(RegExp(r'\s+'), ' ').trim();
    return out;
  }

  factory LibelleCategory.fromJson(Map<String, dynamic> json) {
    // "libelle": "assurance auto ou assurance voiture"
    final aliasList = (json['libelle'] as String)
        .split(' ou ')
        .map((s) => _normalize(s))
        .toList();

    return LibelleCategory(
      aliases: aliasList,
      cat1: json['cat1'],
      cat2: json['cat2'],
      cat3: json['cat3'],
      cat4: json['cat4'],
    );
  }

  bool matches(String input) {
    final normalized = _normalize(input);

    // 1) Exact match sur alias (déjà normalisés)
    if (aliases.contains(normalized)) return true;

    // 2) Match souple : tous les mots d’un alias apparaissent dans l’input (ordre libre)
    for (final alias in aliases) {
      final words = alias.split(' ').where((w) => w.isNotEmpty).toList();
      final allPresent = words.every((w) => normalized.contains(w));
      if (allPresent) return true;
    }
    return false;
  }
}

class LibelleService {
  static final List<LibelleCategory> _categories = [];

  static Future<void> loadLibellesFromAsset() async {
    final String jsonStr = await rootBundle.loadString('assets/libelles.json');
    final List<dynamic> jsonList = jsonDecode(jsonStr);
    _categories
      ..clear()
      ..addAll(jsonList.map((e) => LibelleCategory.fromJson(e)));
  }

  /// Retourne la meilleure catégorie pour l’input (déjà normalisé ou non)
  static LibelleCategory? findCategory(String input) {
    if (_categories.isEmpty) return null;

    // 1) Exact
    for (final cat in _categories) {
      if (cat.aliases.contains(LibelleCategory._normalize(input))) return cat;
    }

    // 2) Souple (tous les mots de l’alias présents)
    for (final cat in _categories) {
      if (cat.matches(input)) return cat;
    }

    return null;
    }
}