import 'package:flutter/material.dart';
import '../services/speech_input_service.dart';

class VoiceInputWidget extends StatefulWidget {
  final String label;
  final void Function(String)? onTextChanged;

  const VoiceInputWidget({super.key, this.label = 'Saisie vocale', this.onTextChanged});

  @override
  State<VoiceInputWidget> createState() => _VoiceInputWidgetState();
}

class _VoiceInputWidgetState extends State<VoiceInputWidget> {
  final TextEditingController _controller = TextEditingController();
  final SpeechInputService _speechInputService = SpeechInputService();
  bool _isListening = false;

  Future<void> _startVoiceInput() async {
    setState(() => _isListening = true);

    final result = await _speechInputService.startVoiceInput();

    setState(() {
      _isListening = false;
      if (result != null && result.isNotEmpty) {
        _controller.text = result;
        widget.onTextChanged?.call(result);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label, style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        TextField(
          controller: _controller,
          maxLines: null,
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              icon: Icon(_isListening ? Icons.mic : Icons.mic_none),
              onPressed: _startVoiceInput,
            ),
          ),
          onChanged: widget.onTextChanged,
        ),
      ],
    );
  }
}