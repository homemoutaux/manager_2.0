// lib/widgets/note_export_dialog.dart
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

class NoteExportDialog extends StatelessWidget {
  final String title;
  final String markdown;
  final String? primaryLabel;
  final void Function()? onPrimary;
  final String? secondaryLabel;
  final void Function()? onSecondary;

  const NoteExportDialog({
    super.key,
    required this.title,
    required this.markdown,
    this.primaryLabel,
    this.onPrimary,
    this.secondaryLabel,
    this.onSecondary,
  });

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900, maxHeight: 700),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Text(title, style: Theme.of(context).textTheme.titleLarge),
            ),
            const Divider(height: 1),
            Expanded(
              child: Markdown(
                data: markdown,
                padding: const EdgeInsets.all(16),
                selectable: true,
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(12.0),
              child: Row(
                children: [
                  if (secondaryLabel != null)
                    OutlinedButton(onPressed: onSecondary, child: Text(secondaryLabel!)),
                  const Spacer(),
                  if (primaryLabel != null)
                    ElevatedButton(onPressed: onPrimary, child: Text(primaryLabel!)),
                ],
              ),
            )
          ],
        ),
      ),
    );
  }
}
