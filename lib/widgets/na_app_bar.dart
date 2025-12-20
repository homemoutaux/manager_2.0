// lib/widgets/na_app_bar.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/layout_mode_provider.dart';

/// AppBar maison avec, de gauche à droite :
/// [palette si onColorTap != null] → [flèche retour (si canPop ou forceBack)] → [titre] → [actions].
///
/// - `onColorTap` : ouvre la personnalisation de couleur (icône palette).
/// - `forceBack` : force l’affichage de la flèche même si Navigator.canPop(context) == false
///                 (utile pour des écrans montés en racine / via replacement).
/// - `onBack`    : callback personnalisé pour le retour; si null => Navigator.maybePop(context).
/// - `foregroundColor` s’applique aux icônes et au titre.
class NAAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final List<Widget>? actions;

  /// Afficher la palette à gauche du back si fourni
  final VoidCallback? onColorTap;

  /// Forcer l’affichage de la flèche (même si canPop == false)
  final bool forceBack;

  /// Callback retour personnalisé; sinon `Navigator.maybePop(context)`
  final VoidCallback? onBack;

  const NAAppBar({
    super.key,
    required this.title,
    this.backgroundColor,
    this.foregroundColor,
    this.actions,
    this.onColorTap,
    this.forceBack = false,
    this.onBack,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final isExplorer = context.watch<LayoutModeProvider>().isExplorer;
    final accent = backgroundColor ?? Theme.of(context).colorScheme.primary;

    final fg = isExplorer
        ? (Theme.of(context).appBarTheme.foregroundColor ?? Colors.black87)
        : (foregroundColor ?? Colors.white);
    final bg = isExplorer
        ? (Theme.of(context).appBarTheme.backgroundColor ?? Colors.white)
        : backgroundColor;

    final canGoBack = Navigator.canPop(context) || forceBack;

    return AppBar(
      backgroundColor: bg,
      foregroundColor: fg,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      bottom: isExplorer
          ? PreferredSize(
              preferredSize: const Size.fromHeight(2),
              child: Container(height: 2, color: accent.withOpacity(0.85)),
            )
          : null,
      // On gère nous-mêmes leading & ordre des éléments
      automaticallyImplyLeading: false,
      titleSpacing: 0,
      title: Row(
        children: [
          if (onColorTap != null)
            IconButton(
              tooltip: 'Personnaliser la couleur',
              icon: const Icon(Icons.color_lens),
              color: fg,
              onPressed: onColorTap,
            ),
          if (canGoBack)
            IconButton(
              tooltip: 'Retour',
              icon: const Icon(Icons.arrow_back_ios_new_rounded),
              color: fg,
              onPressed: onBack ?? () => Navigator.maybePop(context),
            ),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontWeight: FontWeight.w600,
                fontSize: 20,
              ),
            ),
          ),
        ],
      ),
      actions: actions,
      iconTheme: IconThemeData(color: fg),
    );
  }
}
