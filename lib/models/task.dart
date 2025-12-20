import 'package:cloud_firestore/cloud_firestore.dart';

class Task {
  final String id;
  final String title;
  final String? content;
  final String? priority;
  final DateTime? date;
  final bool archived;
  final Timestamp? archivedAt;
  final bool deleted;
  final Timestamp? deletedAt;
  final Timestamp createdAt;

  Task({
    required this.id,
    required this.title,
    this.content,
    this.priority,
    this.date,
    required this.archived,
    this.archivedAt,
    required this.deleted,
    this.deletedAt,
    required this.createdAt,
  });

  factory Task.fromDoc(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return Task(
      id: doc.id,
      title: data['title'] ?? '',
      content: data['content'],
      priority: data['priority'],
      date: (data['date'] as Timestamp?)?.toDate(),
      archived: data['archived'] ?? false,
      archivedAt: data['archivedAt'],
      deleted: data['deleted'] ?? false,
      deletedAt: data['deletedAt'],
      createdAt: data['createdAt'] ?? Timestamp.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'content': content,
      'priority': priority,
      'date': date != null ? Timestamp.fromDate(date!) : null,
      'archived': archived,
      'archivedAt': archivedAt,
      'deleted': deleted,
      'deletedAt': deletedAt,
      'createdAt': createdAt,
    };
  }
}