// 📁 lib/services/json_storage_service.dart

import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

class JsonStorageService {
  // Retourne le chemin complet du fichier dans le répertoire local
  Future<File> _getFile(String filename) async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$filename');
  }

  // Lit un fichier JSON et retourne son contenu sous forme de Map
  Future<List<dynamic>> readJson(String filename) async {
    try {
      final file = await _getFile(filename);
      if (!await file.exists()) {
        await file.writeAsString(jsonEncode([]));
      }
      final contents = await file.readAsString();
      return jsonDecode(contents);
    } catch (e) {
      return [];
    }
  }

  // Écrit une liste dans un fichier JSON
  Future<void> writeJson(String filename, List<dynamic> data) async {
    final file = await _getFile(filename);
    await file.writeAsString(jsonEncode(data));
  }

  // Ajoute un élément à la fin du fichier JSON
  Future<void> appendToJson(String filename, Map<String, dynamic> newItem) async {
    final data = await readJson(filename);
    data.add(newItem);
    await writeJson(filename, data);
  }

  // Supprime un élément par ID (si présent)
  Future<void> deleteFromJson(String filename, String id) async {
    final data = await readJson(filename);
    data.removeWhere((item) => item['id'] == id);
    await writeJson(filename, data);
  }
}