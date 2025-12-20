import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../services/email_service.dart';

/// Fenêtre d’envoi d’un dossier ou d’une note par mail
class ArchiveSendMailDialog extends StatefulWidget {
  final String title;
  final String content;
  final File? attachment;

  const ArchiveSendMailDialog({
    super.key,
    required this.title,
    required this.content,
    this.attachment,
  });

  @override
  State<ArchiveSendMailDialog> createState() => _ArchiveSendMailDialogState();
}

class _ArchiveSendMailDialogState extends State<ArchiveSendMailDialog> {
  final _toCtrl = TextEditingController();
  bool _sending = false;
  List<String> _recent = const [];

  @override
  void initState() {
    super.initState();
    _loadRecent();
  }

  Future<void> _loadRecent() async {
    final list = await EmailService.instance.getRecentEmails();
    if (!mounted) return;
    setState(() => _recent = list);
  }

  Future<void> _send() async {
    final to = _toCtrl.text.trim();
    if (to.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Saisis une adresse email.')),
      );
      return;
    }

    setState(() => _sending = true);

    final attachments = <File>[];
    if (widget.attachment != null && await widget.attachment!.exists()) {
      attachments.add(widget.attachment!);
    } else {
      // Sinon on fabrique un PDF temporaire avec le contenu
      final pdf = pw.Document();
      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(24),
          build: (ctx) => [
            pw.Text(
              widget.title.isEmpty ? 'Note' : widget.title,
              style: pw.TextStyle(
                fontSize: 20,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 16),
            pw.Text(widget.content),
          ],
        ),
      );

      final dir = await getTemporaryDirectory();
      String safeTitle =
          widget.title.trim().isEmpty ? 'note' : widget.title.trim();
      safeTitle = safeTitle.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');

      final f = File('${dir.path}/$safeTitle.pdf');
      await f.writeAsBytes(await pdf.save());
      attachments.add(f);
    }

    try {
      // IMPORTANT : EmailService.sendEmail demande un paramètre nommé `context`
      await EmailService.instance.sendEmail(
        context: context,
        to: to,
        subject: widget.title.isEmpty ? 'Note' : widget.title,
        body: widget.content,
        attachments: attachments,
      );
      await EmailService.instance.saveRecentEmail(to);

      if (!mounted) return;
      setState(() => _sending = false);
      Navigator.pop(context, true); // on considère OK si pas d’exception
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      Navigator.pop(context, false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Envoyer par mail'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _toCtrl,
              decoration: InputDecoration(
                labelText: 'Destinataire',
                hintText: 'ex: nom@domaine.com',
                suffixIcon: _recent.isEmpty
                    ? null
                    : PopupMenuButton<String>(
                        icon: const Icon(Icons.arrow_drop_down),
                        onSelected: (v) {
                          _toCtrl.text = v;
                        },
                        itemBuilder: (_) => _recent
                            .map((e) => PopupMenuItem(
                                  value: e,
                                  child: Text(e),
                                ))
                            .toList(),
                      ),
              ),
              keyboardType: TextInputType.emailAddress,
            ),
            const SizedBox(height: 12),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text('Le contenu sera joint en .txt'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _sending ? null : () => Navigator.pop(context, false),
          child: const Text('Annuler'),
        ),
        ElevatedButton.icon(
          onPressed: _sending ? null : _send,
          icon: _sending
              ? const SizedBox(
                  width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.send),
          label: const Text('Envoyer'),
        ),
      ],
    );
  }
}
