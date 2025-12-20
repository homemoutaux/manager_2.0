import 'package:notes_agenda/models/expense.dart';

/// Service qui analyse un libellé de dépense et retourne ses catégories.
/// On peut enrichir les mots-clés pour chaque type de dépense.
class CategorizationService {
  /// Retourne [cat1, cat2, cat3, cat4]
  static Future<List<String>> categorize(String title, double amount) async {
    final lower = title.toLowerCase();

    // Impôts / Taxes
    if (_containsAny(lower, [
      'impôt', 'impots', 'impôt revenu', 'impot revenu',
      'taxe', 'taxe foncière', 'taxe habitation', 'impôt sur le revenu'
    ])) return ['Impôts', '', '', ''];

    // Big Dépenses (hors impôts)
    if (_containsAny(lower, [
      'voiture', 'auto', 'réparation', 'travaux', 'électroménager', 'meuble'
    ])) return ['Big Dépense', '', '', ''];

    // Crédit
    if (_containsAny(lower, [
      'crédit', 'credit', 'prêt', 'pret'
    ])) return ['Crédit', '', '', ''];

    // Placement
    if (_containsAny(lower, [
      'placement', 'épargne', 'assurance vie', 'livret'
    ])) return ['Placement', '', '', ''];

    // Remboursement
    if (_containsAny(lower, [
      'remboursement', 'remb', 'rembourse'
    ])) return ['Remboursement', '', '', ''];

    // Virement
    if (_containsAny(lower, [
      'virement', 'transfert'
    ])) return ['Virement', '', '', ''];

    // Titres Restaurant
    if (_containsAny(lower, [
      'titre restaurant', 'tr -', 'tr+', 'ticket resto', 'resto'
    ])) {
      if (amount < 0) return ['TR -', '', '', ''];
      return ['TR +', '', '', ''];
    }

    // Alimentation
    if (_containsAny(lower, [
      'supermarché', 'courses', 'intermarché', 'carrefour', 'auchan', 'leclerc'
    ])) return ['Alimentation', '', '', ''];

    // Quotidien
    if (_containsAny(lower, [
      'pharmacie', 'boulangerie', 'pressing'
    ])) return ['Quotidien', '', '', ''];

    // Loisirs
    if (_containsAny(lower, [
      'cinéma', 'cinema', 'netflix', 'spotify', 'concert', 'spectacle'
    ])) return ['Loisirs', '', '', ''];

    // Transports
    if (_containsAny(lower, [
      'essence', 'carburant', 'péage', 'péages', 'train', 'sncf'
    ])) return ['Transport', '', '', ''];

    // Si rien ne correspond
    return ['???', '', '', ''];
  }

  static bool _containsAny(String text, List<String> patterns) {
    for (final p in patterns) {
      if (text.contains(p.toLowerCase())) return true;
    }
    return false;
  }
}