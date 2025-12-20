// lib/widgets/round_button_grid.dart
import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Grille adaptative qui:
/// - garde l'ordre par lignes (Row -> Row -> ...),
/// - ajuste la taille des tuiles pour **remplir la hauteur sans scroll**,
/// - n'utilise pas toute la largeur si le parent limite (ex: paysage),
/// - affiche le label sous l'icône si [showLabels]=true.
///
/// Paramètres utiles:
/// - [buttonGroups]: List<List<Map>> avec au moins { key, label, icon }.
/// - [fixedItemSize]: force une taille carrée des tuiles (utile en paysage).
/// - [rowAlignment]/[columnAlignment]: permet de centrer/équilibrer l'espace.
/// - [padding]: marges internes (par ex. réservations pour des boutons en coin).
///
/// Nouveaux paramètres pour l'option "Dessiner":
/// - [includeDrawButton]: si true, ajoute un bouton "Dessiner" s'il n'existe pas déjà.
/// - [drawKey]/[drawLabel]/[drawIcon]/[drawColor]: personnalisations du bouton.
/// - [drawRowIndex]: ligne où insérer le bouton.
class RoundButtonGrid extends StatelessWidget {
  final List<List<Map<String, dynamic>>> buttonGroups;
  final Color Function(String key)? getColor;
  final IconData Function(String key)? getIcon;
  final void Function(String key)? onTap;
  final void Function(String key)? onLongPress;

  final EdgeInsets padding;
  final bool showLabels;

  /// Force la taille carrée des tuiles (sinon taille auto calculée).
  final double? fixedItemSize;

  /// Alignement horizontal entre éléments d'une ligne.
  final MainAxisAlignment rowAlignment;

  /// Alignement vertical (espacement des lignes).
  final MainAxisAlignment columnAlignment;

  // ==== Options "Dessiner" ====
  final bool includeDrawButton;
  final String drawKey;
  final String drawLabel;
  final IconData drawIcon;
  final Color? drawColor;

  /// Indice de ligne où insérer le bouton "Dessiner".
  /// - null => dernière ligne
  /// - < 0 => crée une nouvelle ligne avec uniquement ce bouton
  final int? drawRowIndex;

  const RoundButtonGrid({
    super.key,
    required this.buttonGroups,
    this.getColor,
    this.getIcon,
    this.onTap,
    this.onLongPress,
    this.padding = EdgeInsets.zero,
    this.showLabels = true,
    this.fixedItemSize,
    this.rowAlignment = MainAxisAlignment.center,
    this.columnAlignment = MainAxisAlignment.center,
    // Nouveaux défauts
    this.includeDrawButton = false,
    this.drawKey = 'dessiner',
    this.drawLabel = 'Dessiner',
    this.drawIcon = Icons.brush,
    this.drawColor,
    this.drawRowIndex,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      // Copie modifiable pour éventuelle insertion du bouton "Dessiner"
      final groups = buttonGroups
          .map((row) => row.map((m) => Map<String, dynamic>.from(m)).toList())
          .toList();

      // Détecte la présence d'un bouton avec la même key
      bool hasDraw = false;
      for (final row in groups) {
        for (final m in row) {
          final k = m['key'];
          if (k is String && k == drawKey) {
            hasDraw = true;
            break;
          }
        }
        if (hasDraw) break;
      }

      // Ajoute le bouton "Dessiner" si demandé et absent
      if (includeDrawButton && !hasDraw) {
        final Color fallbackColor =
            drawColor ?? Theme.of(context).colorScheme.primary;
        final drawTile = <String, dynamic>{
          'key': drawKey,
          'label': drawLabel,
          'icon': drawIcon,
          'color': fallbackColor,
        };

        if (groups.isEmpty) {
          groups.add([drawTile]);
        } else {
          final idx = drawRowIndex;
          if (idx == null) {
            groups.last.add(drawTile);
          } else if (idx < 0) {
            groups.insert(0, [drawTile]);
          } else {
            final safe =
                idx >= 0 && idx < groups.length ? idx : (groups.length - 1);
            groups[safe].add(drawTile);
          }
        }
      }

      final totalW = constraints.maxWidth.isFinite
          ? constraints.maxWidth
          : MediaQuery.sizeOf(context).width;
      final totalH = constraints.maxHeight.isFinite
          ? constraints.maxHeight
          : MediaQuery.sizeOf(context).height;

      final usableW = (totalW - padding.horizontal).clamp(0.0, double.infinity);
      final usableH = (totalH - padding.vertical).clamp(0.0, double.infinity);

      final rows = groups.length;
      final colsMax =
          groups.fold<int>(0, (m, r) => r.length > m ? r.length : m);

      // Gap auto
      final shortest = math.min(usableW, usableH);
      final baseScale = (shortest / 400.0).clamp(0.70, 1.30);
      final gap = (16.0 * baseScale).clamp(10.0, 24.0);

      // Taille auto si fixedItemSize non fourni
      final double itemSizeAutoW =
          colsMax > 0 ? (usableW - (colsMax - 1) * gap) / colsMax : usableW;
      final double itemSizeAutoH =
          rows > 0 ? (usableH - (rows - 1) * gap) / rows : usableH;
      final double computedAuto =
          math.min(itemSizeAutoW, itemSizeAutoH).clamp(64.0, 220.0);

      // 🔒 Anti-overflow
      final double maxByWidth =
          colsMax > 0 ? (usableW - (colsMax - 1) * gap) / colsMax : usableW;
      final double maxByHeight =
          rows > 0 ? (usableH - (rows - 1) * gap) / rows : usableH;
      const double epsilon = 0.5;
      final double hardCap = math.min(maxByWidth, maxByHeight) - epsilon;

      final double baseSize = (fixedItemSize ?? computedAuto).toDouble();
      final double itemSize =
          math.min(baseSize, hardCap).clamp(48.0, 300.0);

      final double iconSize = (itemSize * 0.52).clamp(26.0, 120.0);
      final double radius = (itemSize * 0.20).clamp(12.0, 22.0);
      final double labelFont = (itemSize * 0.16).clamp(11.0, 16.0);

      // Centrage vertical (si marge).
      final neededH = rows * itemSize + (rows - 1) * gap;
      final extraTop = ((usableH - neededH) / 2).clamp(0.0, double.infinity);

      return Padding(
        padding: padding.copyWith(top: padding.top + extraTop),
        child: Column(
          mainAxisSize: MainAxisSize.max,
          mainAxisAlignment: columnAlignment,
          children: [
            for (int r = 0; r < rows; r++) ...[
              _RowKeepOrder(
                children: [
                  for (int c = 0; c < groups[r].length; c++)
                    _Tile(
                      data: groups[r][c],
                      size: itemSize,
                      radius: radius,
                      iconSize: iconSize,
                      labelFont: labelFont,
                      colorResolver: getColor,
                      iconResolver: getIcon,
                      onTap: onTap,
                      onLongPress: onLongPress,
                      showLabel: showLabels,
                    ),
                ],
                gap: gap,
                alignment: rowAlignment,
              ),
              if (r != rows - 1) SizedBox(height: gap),
            ],
          ],
        ),
      );
    });
  }
}

class _RowKeepOrder extends StatelessWidget {
  final List<Widget> children;
  final double gap;
  final MainAxisAlignment alignment;

  const _RowKeepOrder({
    required this.children,
    required this.gap,
    required this.alignment,
  });

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    return Row(
      mainAxisAlignment: alignment,
      children: _withGaps(children, gap),
    );
  }

  List<Widget> _withGaps(List<Widget> items, double gap) {
    if (items.length <= 1) return items;
    final out = <Widget>[];
    for (var i = 0; i < items.length; i++) {
      out.add(items[i]);
      if (i != items.length - 1) out.add(SizedBox(width: gap));
    }
    return out;
  }
}

class _Tile extends StatelessWidget {
  final Map<String, dynamic> data;
  final double size;
  final double radius;
  final double iconSize;
  final double labelFont;
  final Color Function(String key)? colorResolver;
  final IconData Function(String key)? iconResolver;
  final void Function(String key)? onTap;
  final void Function(String key)? onLongPress;
  final bool showLabel;

  const _Tile({
    required this.data,
    required this.size,
    required this.radius,
    required this.iconSize,
    required this.labelFont,
    required this.colorResolver,
    required this.iconResolver,
    required this.onTap,
    required this.onLongPress,
    required this.showLabel,
  });

  @override
  Widget build(BuildContext context) {
    final String? key = data['key'] as String?;
    final String? label = data['label'] as String?;
    final IconData icon = (iconResolver != null && key != null)
        ? iconResolver!(key)
        : (data['icon'] as IconData?) ?? Icons.help_outline;

    final Color color = (colorResolver != null && key != null)
        ? colorResolver!(key)
        : (data['color'] as Color?) ?? Colors.grey;

    // 🔹 Orientation pour différencier portrait / paysage
    final media = MediaQuery.of(context);
    final bool isPortrait = media.orientation == Orientation.portrait;

    // Police un peu plus petite en portrait pour caser davantage de texte au besoin
    final double effectiveLabelFont =
        isPortrait ? (labelFont * 0.9) : labelFont;

    return GestureDetector(
      onTap: (key != null && onTap != null) ? () => onTap!(key) : null,
      onLongPress:
          (key != null && onLongPress != null) ? () => onLongPress!(key) : null,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(radius),
          boxShadow: const [
            BoxShadow(
              color: Colors.black26,
              blurRadius: 6,
              offset: Offset(2, 3),
            ),
          ],
        ),
        padding: EdgeInsets.all(size * 0.12),
        child: Column(
          mainAxisAlignment:
              showLabel ? MainAxisAlignment.spaceEvenly : MainAxisAlignment.center,
          children: [
            Flexible(
              flex: showLabel ? 6 : 10,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Icon(icon, size: iconSize, color: Colors.white),
              ),
            ),
            if (showLabel) ...[
              const SizedBox(height: 4),
              Flexible(
                flex: 4,
                child: isPortrait
                    // 🔹 PORTRAIT : une seule ligne, pas de coupure de mot,
                    // le texte est réduit pour rentrer dans la largeur de la tuile.
                    ? FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label ?? '',
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.visible,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: effectiveLabelFont,
                            fontWeight: FontWeight.w600,
                            height: 1.15,
                            shadows: const [
                              Shadow(
                                color: Colors.black38,
                                offset: Offset(0.5, 0.5),
                                blurRadius: 1.5,
                              ),
                            ],
                          ),
                        ),
                      )
                    // 🔹 PAYSAGE : on garde 2 lignes max + ellipsis
                    : Text(
                        label ?? '',
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: effectiveLabelFont,
                          fontWeight: FontWeight.w600,
                          height: 1.15,
                          shadows: const [
                            Shadow(
                              color: Colors.black38,
                              offset: Offset(0.5, 0.5),
                              blurRadius: 1.5,
                            ),
                          ],
                        ),
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
