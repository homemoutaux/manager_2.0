// lib/main.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:window_manager/window_manager.dart';

// ✅ Assistant (DB locale)
import 'assistant_manager_module.dart';
import 'bootstrap_desktop.dart';

// Firebase options
import 'firebase_options.dart';

// Écrans
import 'screens/hse/near_miss_form_screen.dart';
import 'screens/agenda_tasks_screen.dart';
import 'screens/home_screen.dart';
import 'screens/tasks_screen.dart';
import 'screens/agenda_screen.dart';
import 'screens/priorities_screen.dart';
import 'screens/archives_screen.dart';
import 'screens/trash_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/bloc_note_unifie_screen.dart';
import 'screens/global_search_screen.dart';
import 'screens/maintenance_fix_screen.dart';
import 'screens/rubriques_list_page.dart';

// Mode d'affichage global (tiles / explorer)
import 'providers/layout_mode_provider.dart';

// Hive
import 'package:hive_flutter/hive_flutter.dart';
import 'models/expense.dart';

Future<void> _initWindowManagerIfDesktop() async {
  final isDesktop = !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.macOS);

  if (!isDesktop) return;

  await windowManager.ensureInitialized();

  const windowOptions = WindowOptions(
    titleBarStyle: TitleBarStyle.normal,
    backgroundColor: Colors.transparent,
    skipTaskbar: false,
    fullScreen: false,
  );

  await windowManager.waitUntilReadyToShow(windowOptions, () async {
    await windowManager.show();
    await windowManager.focus();
  });
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 🔹 Init SQLite FFI sur Windows / Linux
  if (!kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux)) {
    await initDesktopSqlite();
  }


  // ✅ Assistant (SQLite sur mobile/desktop, mémoire sur web)
  await AssistantDB.ensureInitialized();

  // Desktop window manager
  await _initWindowManagerIfDesktop();

  // Firebase
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    // ignore: avoid_print
    print('✅ Firebase initialized');
  } catch (e) {
    // ignore: avoid_print
    print('❌ Firebase init error: $e');
  }

  // Auth anonyme
  try {
    await FirebaseAuth.instance.signInAnonymously();
    // ignore: avoid_print
    print('✅ Signed in anonymously: ${FirebaseAuth.instance.currentUser?.uid}');
  } catch (e) {
    // ignore: avoid_print
    print('⚠️ Anonymous sign-in failed: $e');
  }

  // Hive
  try {
    await Hive.initFlutter();

    if (!Hive.isAdapterRegistered(0)) {
      Hive.registerAdapter(ExpenseAdapter());
    }
    if (!Hive.isAdapterRegistered(133)) {
    }

    await Hive.openBox<Expense>('expenses');
    await Hive.openBox<Expense>('expenses_trash');

    // ignore: avoid_print
    print('✅ Hive boxes opened');
  } catch (e, st) {
    // ignore: avoid_print
    print('❌ Hive init/open error: $e');
    // ignore: avoid_print
    print(st);
  }

  // Import legacy (optionnel)
  try {
    final nb = 0; // ancien import supprimé
    // ignore: avoid_print
    print('🔄 Legacy import → Hive: $nb élément(s)');
  } catch (e) {
    // ignore: avoid_print
    print('⚠️ Import legacy error: $e');
  }

  // Route initiale (uniquement sur Android / iOS)
  String? screen;

  final isMobile = !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  if (isMobile) {
    const platform = MethodChannel('com.example.notes_agenda/channel');
    try {
      screen = await platform.invokeMethod<String>('getInitialScreen');
      // ignore: avoid_print
      print('✅ Initial screen from platform: $screen');
    } catch (e) {
      // ignore: avoid_print
      print('⚠️ Platform channel error: $e');
    }
  } else {
    // ignore: avoid_print
    print('ℹ️ getInitialScreen: plateforme non mobile → null');
  }

  final normalizedRoute = normalizeRoute(screen);
  runApp(NotesAgendaApp(initialScreen: normalizedRoute));
}

String? normalizeRoute(String? route) {
  if (route == null || route == '/home' || route == 'home') return null;
  if (route == '/blocnote' || route == 'blocnote') return '/bloc_note';
  // Anciennes routes supprimées
  return route;
}

class NotesAgendaApp extends StatelessWidget {
  final String? initialScreen;
  const NotesAgendaApp({super.key, this.initialScreen});

  @override
  Widget build(BuildContext context) {
    // Couleurs pour /1…/10
    const colorCycle = <MaterialColor>[
      Colors.orange,
      Colors.red,
      Colors.green,
      Colors.blue,
      Colors.teal,
      Colors.indigo,
      Colors.purple,
      Colors.cyan,
      Colors.lime,
      Colors.deepOrange,
    ];

    Map<String, WidgetBuilder> numberedRoutes() {
      final map = <String, WidgetBuilder>{};
      for (var i = 1; i <= 10; i++) {
        final color = colorCycle[(i - 1) % colorCycle.length];
        map['/$i'] = (_) => RubriquesListPage(
              collectionName: '$i',
              title: '$i',
              baseColor: color,
            );
      }
      return map;
    }

    return ChangeNotifierProvider(
      create: (_) => LayoutModeProvider()..load(),
      child: Consumer<LayoutModeProvider>(
        builder: (context, layout, _) {
          // Thème "couleurs chatoyantes" (existant)
          final vibrantTheme = ThemeData(
            colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
            useMaterial3: true,
          );

          // Thème "Windows explorateur" : surfaces neutres + couleurs en accent.
          final explorerTheme = vibrantTheme.copyWith(
            scaffoldBackgroundColor: const Color(0xFFF3F3F3),
            appBarTheme: const AppBarTheme(
              backgroundColor: Colors.white,
              foregroundColor: Colors.black87,
              elevation: 0,
              surfaceTintColor: Colors.transparent,
            ),
            cardTheme: const CardThemeData(surfaceTintColor: Colors.transparent),
            elevatedButtonTheme: ElevatedButtonThemeData(
              style: ElevatedButton.styleFrom(
                elevation: 0,
                backgroundColor: Colors.white,
                foregroundColor: Colors.black87,
                side: const BorderSide(color: Colors.black12),
              ),
            ),
            filledButtonTheme: FilledButtonThemeData(
              style: FilledButton.styleFrom(
                elevation: 0,
              ),
            ),
            dividerTheme: const DividerThemeData(space: 1, thickness: 1),
          );

          final theme = layout.isExplorer ? explorerTheme : vibrantTheme;

          return MaterialApp(
            debugShowCheckedModeBanner: false,
            title: 'NotesAgenda',
            theme: theme,
            darkTheme: ThemeData(
              colorScheme: ColorScheme.fromSeed(
                seedColor: Colors.deepPurple,
                brightness: Brightness.dark,
              ),
              useMaterial3: true,
            ),
            themeMode: ThemeMode.system,
            locale: const Locale('fr', 'FR'),
            supportedLocales: const [
              Locale('fr', 'FR'),
              Locale('en', 'US'),
            ],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: Root(initialScreen: initialScreen),
            routes: {
        NearMissFormScreen.routeName: (_) => const NearMissFormScreen(),

        '/agenda_tasks': (_) => const AgendaTasksScreen(),
        '/tasks': (_) => const TasksScreen(),
        '/agenda': (_) => const AgendaScreen(),
        '/priorities': (_) => const PrioritiesScreen(),
        '/archives': (_) => const ArchivesScreen(),
        '/trash': (_) => const TrashScreen(),
        '/bloc_note': (_) => const BlocNoteUnifieScreen(),
        '/bloc_note_archives': (_) => const BlocNoteUnifieScreen(),
        '/settings': (_) => const SettingsScreen(),

        // Utilitaires / outils
        '/global_search': (_) => const GlobalSearchScreen(),
        '/maintenance_fix': (_) => const MaintenanceFixScreen(),
            }..addAll(numberedRoutes()),
          );
        },
      ),
    );
  }
}

class Root extends StatelessWidget {
  final String? initialScreen;
  const Root({super.key, this.initialScreen});

  @override
  Widget build(BuildContext context) {
    if (initialScreen != null && initialScreen != '/home') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Navigator.of(context).pushReplacementNamed(initialScreen!);
        // ignore: avoid_print
        print('🔁 Redirecting to $initialScreen');
      });
    }
    // ignore: avoid_print
    print('🏠 Showing home screen (no login)');
    // ✅ même HomeScreen pour Android, Web ET Windows
    return const HomeScreen();
  }
}
