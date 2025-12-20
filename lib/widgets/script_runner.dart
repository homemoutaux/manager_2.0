// lib/widgets/script_runner.dart
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

class ScriptRunner extends StatefulWidget {
  final String scriptMarkdown;
  final String scenarioTitle;
  const ScriptRunner({super.key, required this.scriptMarkdown, required this.scenarioTitle});

  @override
  State<ScriptRunner> createState() => _ScriptRunnerState();
}

class _ScriptRunnerState extends State<ScriptRunner> {
  late final List<String> _steps;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _steps = _splitSteps(widget.scriptMarkdown);
  }

  List<String> _splitSteps(String md) {
    final lines = md.split('\n');
    final List<String> chunks = [];
    final buffer = StringBuffer();
    for (final l in lines) {
      if (RegExp(r'^\s*\d+\.[\)\s]').hasMatch(l) && buffer.isNotEmpty) {
        chunks.add(buffer.toString());
        buffer.clear();
      }
      buffer.writeln(l);
    }
    if (buffer.isNotEmpty) chunks.add(buffer.toString());
    return chunks.isEmpty ? [md] : chunks;
  }

  void _next() => setState(() => _index = (_index + 1).clamp(0, _steps.length - 1));
  void _prev() => setState(() => _index = (_index - 1).clamp(0, _steps.length - 1));

  @override
  Widget build(BuildContext context) {
    final total = _steps.isEmpty ? 1 : _steps.length;
    final progress = ((_index + 1) / total).clamp(0.0, 1.0);
    return Scaffold(
      appBar: AppBar(title: Text('Script – ${widget.scenarioTitle}')),
      body: Column(
        children: [
          LinearProgressIndicator(value: progress),
          Expanded(
            child: Markdown(
              data: _steps[_index],
              padding: const EdgeInsets.all(16),
              selectable: true,
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _index > 0 ? _prev : null,
                    icon: const Icon(Icons.chevron_left),
                    label: const Text('Précédent'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _index < total - 1 ? _next : null,
                    icon: const Icon(Icons.chevron_right),
                    label: Text(_index < total - 1 ? 'Suivant' : 'Terminé'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
