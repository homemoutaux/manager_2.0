
// lib/widgets/app_action_menu.dart
import 'package:flutter/material.dart';

enum AppActionType { open, rename, move, archive, delete, restore }

class AppAction {
  final AppActionType type;
  final String label;
  final IconData icon;
  const AppAction(this.type, this.label, this.icon);
}

class AppActionMenu extends StatelessWidget {
  final List<AppActionType> availableActions;
  final void Function(AppActionType action) onSelected;
  final double iconSize;
  final IconData triggerIcon;

  const AppActionMenu({
    super.key,
    required this.availableActions,
    required this.onSelected,
    this.iconSize = 22,
    this.triggerIcon = Icons.more_vert,
  });

  static const _defs = <AppActionType, AppAction>{
    AppActionType.open:    AppAction(AppActionType.open,    'Ouvrir', Icons.open_in_new),
    AppActionType.rename:  AppAction(AppActionType.rename,  'Renommer', Icons.edit),
    AppActionType.move:    AppAction(AppActionType.move,    'Déplacer', Icons.drive_file_move),
    AppActionType.archive: AppAction(AppActionType.archive, 'Archiver', Icons.archive_outlined),
    AppActionType.delete:  AppAction(AppActionType.delete,  'Supprimer', Icons.delete_outline),
    AppActionType.restore: AppAction(AppActionType.restore, 'Restaurer', Icons.settings_backup_restore),
  };

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<AppActionType>(
      icon: Icon(triggerIcon, size: iconSize),
      onSelected: onSelected,
      itemBuilder: (context) {
        return availableActions.map((a) {
          final def = _defs[a]!;
          return PopupMenuItem<AppActionType>(
            value: a,
            child: Row(
              children: [
                Icon(def.icon, size: 20),
                const SizedBox(width: 8),
                Text(def.label),
              ],
            ),
          );
        }).toList();
      },
    );
  }
}
