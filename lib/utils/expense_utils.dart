import 'package:notes_agenda/models/expense.dart';

class ExpenseUtils {
  static bool isTax(Expense e) {
    String n(String s) => s.trim().toLowerCase();
    final t = n(e.title);
    final c1 = n(e.cat1), c2 = n(e.cat2), c3 = n(e.cat3), c4 = n(e.cat4);

    const taxWords = [
      'impôt', 'impots', 'impot', 'impôt revenu', 'impot revenu',
      'taxe', 'taxe foncière', 'taxe habitation', 'impôt sur le revenu'
    ];

    bool hit(String v) => v.isNotEmpty && taxWords.any((w) => v.contains(w));

    // Titre ou catégories
    if (hit(t) || hit(c1) || hit(c2) || hit(c3) || hit(c4)) return true;

    // Raccourcis fréquents observés dans tes données
    if (c2 == 'impots' || c2 == 'impôts') return true;
    if (c3 == 'impôt' || c4 == 'impôt') return true;

    return false;
  }
}
