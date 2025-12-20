import 'dart:async';
import 'package:flutter/services.dart';
import 'model.dart';

class Recognizer {
  static const MethodChannel _channel = MethodChannel('vosk_flutter');

  final Model model;
  StreamController<String>? _partialController;
  StreamController<String>? _finalController;

  Stream<String> get partialResults => _partialController!.stream;
  Stream<String> get finalResults => _finalController!.stream;

  Recognizer(this.model) {
    _partialController = StreamController<String>.broadcast();
    _finalController = StreamController<String>.broadcast();

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onPartialResult') {
        _partialController?.add(call.arguments as String);
      } else if (call.method == 'onFinalResult') {
        _finalController?.add(call.arguments as String);
      }
    });
  }

  Future<void> start() async {
    await _channel.invokeMethod('start', {'modelPath': model.path});
  }

  Future<void> stop() async {
    await _channel.invokeMethod('stop');
  }

  void dispose() {
    _partialController?.close();
    _finalController?.close();
  }
}