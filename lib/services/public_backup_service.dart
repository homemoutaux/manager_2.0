// lib/services/public_backup_service.dart
//
// Stub neutre : ce service utilisait auparavant le package `shared_storage`
// pour des sauvegardes automatiques dans un dossier public.
// On n'utilise plus cette approche. Ce fichier reste pour éviter
// les erreurs d'import éventuelles ailleurs dans le projet.
//
// Toutes les méthodes sont no-op / valeurs par défaut.

class PublicBackupService {
  const PublicBackupService();

  /// Historique : permettait de choisir/retourner un dossier public (SAF).
  /// Stub -> toujours null (pas de dossier persistant).
  Future<Uri?> requestBackupFolderUri() async => null;

  /// Indique si un dossier persistant était enregistré.
  bool get hasPersistedUri => false;

  /// Efface le dossier persistant (s’il existait).
  Future<void> clearPersistedUri() async {}

  /// Sauvegarde CSV vers le dossier persistant.
  /// Stub -> no-op, renvoie false (pas de sauvegarde faite).
  Future<bool> saveCsvToPersistedUri(List<int> bytes) async => false;

  /// Sauvegarde CSV en tant que « dernier export » dans le dossier persistant.
  /// Stub -> no-op, renvoie false.
  Future<bool> saveCsvAsLatest(List<int> bytes) async => false;
}