import 'package:vosk_flutter_2/vosk_flutter_2.dart';

class VoskService {
  final _vosk = VoskFlutterPlugin.instance();

  late Model _model;
  SpeechService? _speechService;
  Recognizer? _recognizer;

  Future<void> init() async {
    _model = await ModelLoader().loadFromAssets('assets/models/vosk-model-small-fr-0.22');
    _recognizer = await _vosk.createRecognizer(model: _model, sampleRate: 16000);
    _speechService = await _vosk.initSpeechService(_recognizer!);
  }

  Future<void> start({
    required Function(String) onPartial,
    required Function(String) onFinal,
  }) async {
    _speechService?.onPartial().listen((text) => onPartial(text));
    _speechService?.onResult().listen((text) => onFinal(text));
    await _speechService?.start();
  }

  Future<void> stop() async {
    await _speechService?.stop();
  }

  Future<void> cancel() async {
    await _speechService?.cancel();
  }
}
✅ Étape 6 – Utiliser dans ton Bloc-note
Par exemple dans bloc_note_screen.dart :

dart
Copier
Modifier
late final VoskService _voskService;
String _partialText = '';

@override
void initState() {
  super.initState();
  _voskService = VoskService();
  _voskService.init();
}

void _startListening() {
  _voskService.start(
    onPartial: (text) {
      setState(() => _partialText = text);
    },
    onFinal: (text) {
      setState(() {
        // Ajoute au bloc-note final ici
        _controller.text += text + ' ';
        _partialText = '';
      });
    },
  );
}