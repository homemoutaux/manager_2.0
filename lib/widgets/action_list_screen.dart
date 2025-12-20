import 'package:flutter/material.dart';

class ActionItemTile extends StatelessWidget {
  final String title;
  final String? subtitle;
  final VoidCallback? onArchive;
  final VoidCallback? onDelete;
  final VoidCallback? onRestore;
  final bool isInTrash;

  const ActionItemTile({
    super.key,
    required this.title,
    this.subtitle,
    this.onArchive,
    this.onDelete,
    this.onRestore,
    this.isInTrash = false,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: ListTile(
        title: Text(title),
        subtitle: subtitle != null ? Text(subtitle!) : null,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isInTrash && onRestore != null)
              IconButton(icon: const Icon(Icons.restore), onPressed: onRestore),
            IconButton(
              icon: Icon(
                isInTrash ? Icons.delete_forever : Icons.delete,
                color: Colors.red,
              ),
              onPressed: onDelete,
            ),
            if (!isInTrash && onArchive != null)
              IconButton(icon: const Icon(Icons.archive), onPressed: onArchive),
          ],
        ),
      ),
    );
  }
}