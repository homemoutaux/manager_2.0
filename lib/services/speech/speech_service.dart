import 'package:flutter/foundation.dart';
import 'package:vosk_flutter_local/vosk_flutter_local.dart';

class SpeechService {
  Model? _model;
  Recognizer? _recognizer;

  Future<Model> loadModel(String path) async {
    _model = await Model.fromAsset(path);
    return _model!;
  }

  Recognizer createRecognizer(Model model) {
    _recognizer = Recognizer(model: model, sampleRate: 16000);
    return _recognizer!;
  }

  void listen({
    required Function(String result) onResult,
    required Function(String partial) onPartial,
    required Function(String error) onError,
  }) {
    if (_recognizer == null) {
      onError("Recognizer not initialized");
      return;
    }

    VoskFlutter.start(
      recognizer: _recognizer!,
      onResult: (text) => onResult(text),
      onPartial: (partial) => onPartial(partial),
      onError: (error) => onError(error),
    );
  }

  void stop() {
    VoskFlutter.stop();
  }

  void dispose() {
    _recognizer?.close();
  }
}