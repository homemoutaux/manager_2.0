import 'package:flutter/services.dart';

class Model {
  final String path;

  Model._(this.path);

  /// Charge le modèle depuis les assets
  static Future<Model> fromAsset(String assetPath) async {
    final String modelPath = await _extractAsset(assetPath);
    return Model._(modelPath);
  }

  /// Méthode interne pour extraire les fichiers dans un répertoire accessible par Vosk
  static Future<String> _extractAsset(String assetPath) async {
    const MethodChannel _channel = MethodChannel('vosk_flutter');
    final String extractedPath = await _channel.invokeMethod(
      'loadModel',
      {'assetPath': assetPath},
    );
    return extractedPath;
  }
}