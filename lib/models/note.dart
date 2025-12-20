class Note {
  final String id;
  final String title;
  final String content;
  final bool deleted;

  Note({
    required this.id,
    required this.title,
    required this.content,
    required this.deleted,
  });

  factory Note.fromMap(String id, Map<String, dynamic> data) {
    return Note(
      id: id,
      title: data['title'] ?? '',
      content: data['content'] ?? '',
      deleted: data['deleted'] ?? false,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'content': content,
      'deleted': deleted,
    };
  }
}