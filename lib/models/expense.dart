import 'package:hive/hive.dart';

part 'expense.g.dart';

@HiveType(typeId: 0)
class Expense extends HiveObject {
  @HiveField(0)
  String title;

  @HiveField(1)
  double amount;

  @HiveField(2)
  DateTime date;

  @HiveField(3)
  String cat1;

  @HiveField(4)
  String cat2;

  @HiveField(5)
  String cat3;

  @HiveField(6)
  String cat4;

  /// Champ optionnel : commentaire libre
  @HiveField(7)
  String? comment;

  Expense({
    required this.title,
    required this.amount,
    required this.date,
    required this.cat1,
    required this.cat2,
    required this.cat3,
    required this.cat4,
    this.comment,
  });
}