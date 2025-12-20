class ParsedTransaction {
  final String label;
  final double amount;
  final DateTime date;
  final String category;

  ParsedTransaction({
    required this.label,
    required this.amount,
    required this.date,
    required this.category,
  });
}