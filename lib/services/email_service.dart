import 'dart:io';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

class EmailService {
  EmailService._();
  static final EmailService instance = EmailService._();

  static const _recentKey = 'recent_emails_v1';

  /// Retourne la liste des adresses utilisées récemment (max ~10).
  Future<List<String>> getRecentEmails() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_recentKey) ?? const [];
    return list;
  }

  /// Sauvegarde une adresse e-mail dans la liste "récentes".
  Future<void> _saveRecentEmail(String email) async {
    final e = email.trim();
    if (e.isEmpty) return;

    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_recentKey) ?? const [];

    // On met l'adresse en tête de liste, sans doublon (case insensitive).
    final filtered = [
      e,
      ...list.where((x) => x.toLowerCase() != e.toLowerCase()),
    ];

    // Limiter à 10 pour éviter d'enregistrer trop de choses.
    await prefs.setStringList(
      _recentKey,
      filtered.take(10).toList(),
    );
  }

  /// API publique si tu veux forcer l'ajout d'une adresse dans l'historique.
  Future<void> saveRecentEmail(String email) => _saveRecentEmail(email);

  /// Envoi d'un mail.
  ///
  /// - [to] peut être vide : dans ce cas, le client mail s'ouvre sans destinataire.
  /// - [attachments] : liste de fichiers joints. S'il y en a au moins un,
  ///   on passe par Share.shareXFiles, sinon par mailto:.
  Future<void> sendEmail({
    required BuildContext context,
    required String to,
    required String subject,
    required String body,
    List<File>? attachments,
  }) async {
    try {
      if (to.trim().isNotEmpty) {
        await _saveRecentEmail(to.trim());
      }

      final hasAttachments =
          attachments != null && attachments.isNotEmpty;

      if (hasAttachments) {
        // Avec pièce jointe : feuille de partage (Gmail / Outlook / etc.)
        final files = attachments!.map((f) => XFile(f.path)).toList();
        await Share.shareXFiles(
          files,
          subject: subject,
          text: body.isEmpty ? null : body,
        );
      } else {
        // Sans pièce jointe : lien mailto:
        final params = <String, String>{};
        if (subject.isNotEmpty) params['subject'] = subject;
        if (body.isNotEmpty) params['body'] = body;

        final uri = Uri(
          scheme: 'mailto',
          path: to, // peut être vide : le client mail s'ouvre sans "À"
          queryParameters: params.isEmpty ? null : params,
        );

        if (await canLaunchUrl(uri)) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        } else {
          // Fallback : simple partage de texte si aucun client mail
          await Share.share('$subject\n\n$body');
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur envoi e-mail : $e')),
        );
      }
    }
  }
}
