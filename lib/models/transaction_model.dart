import 'package:cloud_firestore/cloud_firestore.dart';

class TransactionModel {
  final String id;
  final DateTime date;
  final double montant;
  final String type; // Dépense, Crédit, Remboursement, Grosse dépense
  final String libelle;
  final String categorie;
  final DateTime createdAt;

  TransactionModel({
    required this.id,
    required this.date,
    required this.montant,
    required this.type,
    required this.libelle,
    required this.categorie,
    required this.createdAt,
  });

  factory TransactionModel.fromMap(String id, Map<String, dynamic> data) {
    return TransactionModel(
      id: id,
      date: (data['date'] as Timestamp).toDate(),
      montant: (data['montant'] as num).toDouble(),
      type: data['type'] ?? 'Dépense',
      libelle: data['libelle'] ?? '',
      categorie: data['categorie'] ?? 'Inconnue',
      createdAt: (data['createdAt'] as Timestamp).toDate(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'date': Timestamp.fromDate(date),
      'montant': montant,
      'type': type,
      'libelle': libelle,
      'categorie': categorie,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }
}