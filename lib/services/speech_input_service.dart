// 📁 lib/services/speech_input_service.dart

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';

class SpeechInputService {
  static const MethodChannel _channel = MethodChannel('com.notesagenda.speech_input/channel');

  Future<String?> startVoiceInput() async {
    try {
      final String? result = await _channel.invokeMethod('startVoiceInput');
      return result;
    } on PlatformException catch (e) {
      debugPrint('Erreur de dictée vocale: \${e.message}');
      return null;
    }
  }
}
