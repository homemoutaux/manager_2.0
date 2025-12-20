// lib/bootstrap_desktop.dart
// Initialise SQLite (sqflite) pour Windows/Linux via FFI.
// À importer puis appeler AVANT tout accès à la base de données.

import 'dart:io';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// À appeler très tôt dans main(), avant toute ouverture de DB.
Future<void> initDesktopSqlite() async {
  if (Platform.isWindows || Platform.isLinux) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
}
