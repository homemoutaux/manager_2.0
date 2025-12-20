import 'package:flutter/material.dart';

class ContrastWrapper extends StatelessWidget {
  final Color backgroundColor;
  final String title;
  final Widget child;
  final VoidCallback? onFabPressed;
  final IconData? fabIcon;
  final List<Widget>? actions; // ✅ Ajouté ici

  const ContrastWrapper({
    super.key,
    required this.backgroundColor,
    required this.title,
    required this.child,
    this.onFabPressed,
    this.fabIcon,
    this.actions, // ✅ Et ici
  });

  bool _isDark(Color c) => c.computeLuminance() < 0.5;

  @override
  Widget build(BuildContext context) {
    final isDarkBg = _isDark(backgroundColor);
    final textColor = isDarkBg ? Colors.white : Colors.black;
    final fabBgColor = isDarkBg ? Colors.white : Colors.black;
    final fabIconColor = isDarkBg ? Colors.black : Colors.white;

    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: backgroundColor,
        iconTheme: IconThemeData(color: textColor),
        titleTextStyle: TextStyle(
          color: textColor,
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
        title: Text(title),
        elevation: 0,
        actions: actions, // ✅ Injecte ici
      ),
      body: DefaultTextStyle(
        style: TextStyle(color: textColor),
        child: child,
      ),
      floatingActionButton: onFabPressed != null
          ? FloatingActionButton(
              onPressed: onFabPressed,
              backgroundColor: fabBgColor,
              foregroundColor: fabIconColor,
              child: Icon(fabIcon ?? Icons.add),
            )
          : null,
    );
  }
}
