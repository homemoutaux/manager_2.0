import 'package:flutter/material.dart';
import '../services/biometric_helper.dart';

/// Widget qui protège une entité (rubrique, note, etc.)
/// selon sa configuration de sécurité.
class RequireEntityAuth extends StatelessWidget {
  final String parentCollection;
  final String rubriqueId;
  final Widget child;
  final bool preAuthenticated;

  const RequireEntityAuth({
    super.key,
    required this.parentCollection,
    required this.rubriqueId,
    required this.child,
    this.preAuthenticated = false,
  });

  Future<bool> _authenticate(BuildContext context) async {
    final key = 'ent:$parentCollection/$rubriqueId';
    return await BiometricHelper.authenticate(context: context, key: key);
  }

  @override
  Widget build(BuildContext context) {
    if (preAuthenticated) return child;
    return FutureBuilder<bool>(
      future: _authenticate(context),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError || snapshot.data == false) {
          return const Scaffold(
            body: Center(
              child: Text(
                '🔒 Accès refusé',
                style: TextStyle(fontSize: 20, color: Colors.redAccent),
              ),
            ),
          );
        }
        return child;
      },
    );
  }
}
