import '../models/expense.dart';

/// Détermine la catégorie principale (`cat1`) d'une dépense à partir de son libellé.
/// On passe le texte en minuscules pour uniformiser.
String categorizeExpense(Expense expense) {
  final title = expense.title.toLowerCase();

  // Impôts / Taxes
  if (_containsAny(title, [
    'impôt', 'impots', 'impôt revenu', 'impot revenu',
    'taxe', 'taxe foncière', 'taxe habitation', 'impôt sur le revenu'
  ])) return 'Impôts';

  // Big Dépenses (hors impôts)
  if (_containsAny(title, [
    'voiture', 'auto', 'réparation', 'travaux', 'électroménager', 'meuble'
  ])) return 'Big Dépenses';

  // Crédit
  if (_containsAny(title, [
    'crédit', 'credit', 'prêt', 'pret'
  ])) return 'Crédit';

  // Placement
  if (_containsAny(title, [
    'placement', 'épargne', 'assurance vie', 'livret'
  ])) return 'Placement';

  // Remboursement
  if (_containsAny(title, [
    'remboursement', 'remb', 'rembourse'
  ])) return 'Remboursement';

  // Virement
  if (_containsAny(title, [
    'virement', 'transfert'
  ])) return 'Virement';

  // Titres Restaurant
  if (_containsAny(title, [
    'titre restaurant', 'tr -', 'tr+', 'ticket resto', 'resto'
  ])) return 'TR';

  // Alimentation
  if (_containsAny(title, [
    'supermarché', 'courses', 'intermarché', 'carrefour', 'auchan', 'leclerc'
  ])) return 'Alimentation';

  // Quotidien
  if (_containsAny(title, [
    'pharmacie', 'boulangerie', 'pressing'
  ])) return 'Quotidien';

  // Loisirs
  if (_containsAny(title, [
    'cinéma', 'cinema', 'netflix', 'spotify', 'concert', 'spectacle'
  ])) return 'Loisirs';

  // Transports
  if (_containsAny(title, [
    'essence', 'carburant', 'péage', 'péages', 'train', 'sncf'
  ])) return 'Transport';

  // Si rien ne correspond → catégorie "???"
  return '???';
}

/// Vérifie si le texte contient un des mots donnés.
bool _containsAny(String text, List<String> patterns) {
  for (final p in patterns) {
    if (text.contains(p.toLowerCase())) return true;
  }
  return false;
}