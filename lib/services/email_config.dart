// lib/services/email_config.dart
import 'package:shared_preferences/shared_preferences.dart';

class EmailConfig {
  final String smtpServer;
  final int port;
  final bool useSSL;
  final String username;
  final String senderName;

  EmailConfig({
    required this.smtpServer,
    required this.port,
    required this.useSSL,
    required this.username,
    required this.senderName,
  });

  Map<String, dynamic> toMap() => {
        'smtpServer': smtpServer,
        'port': port,
        'useSSL': useSSL,
        'username': username,
        'senderName': senderName,
      };

  static Future<EmailConfig?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final smtp = prefs.getString('smtp_server');
    if (smtp == null) return null;
    return EmailConfig(
      smtpServer: smtp,
      port: prefs.getInt('smtp_port') ?? 587,
      useSSL: prefs.getBool('smtp_ssl') ?? true,
      username: prefs.getString('smtp_username') ?? '',
      senderName: prefs.getString('smtp_sender_name') ?? '',
    );
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('smtp_server', smtpServer);
    await prefs.setInt('smtp_port', port);
    await prefs.setBool('smtp_ssl', useSSL);
    await prefs.setString('smtp_username', username);
    await prefs.setString('smtp_sender_name', senderName);
  }
}
