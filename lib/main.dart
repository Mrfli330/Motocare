import 'dart:io' show Platform;
import 'dart:ui' show PlatformDispatcher;
import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:motocare/features/auth/screens/splash_screen.dart';
import 'package:motocare/core/theme/app_theme.dart';
import 'package:motocare/services/notification_service.dart';
import 'package:motocare/services/supabase_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

/// Inisialisasi database SQLite sesuai platform.
///
/// - Android/iOS: gunakan `sqflite` plugin native (default, tidak di-override
///   agar tetap native & optimal).
/// - Desktop (Windows/Linux/macOS): wajib `sqflite_common_ffi` — `sqflite`
///   tidak menyediakan implementasi desktop, tanpa override `openDatabase()`
///   akan throw "databaseFactory not initialized".
/// - Web: SQLite WebAssembly via `sqflite_common_ffi_web` (IndexedDB/OPFS).
///   File `web/sqlite3.wasm` dan `web/sqflite_sw.js` hasil
///   `dart run sqflite_common_ffi_web:setup` sudah ter-bundle; path ini
///   tetap memakai database lokal (cache + mirror offline) persis seperti
///   native, sehingga auth offline & fitur legacy tetap jalan di web.
void _initDatabase() {
  if (kIsWeb) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiWeb;
    debugPrint('DEBUG main: databaseFactory (web/wasm) = $databaseFactory');
    return;
  }
  // Android & iOS: biarkan sqflite native menangani (sudah otomatis via plugin).
  // Desktop: wajib FFI.
  final isDesktop =
      Platform.isWindows || Platform.isLinux || Platform.isMacOS;
  if (isDesktop) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
  debugPrint('DEBUG main: databaseFactory = $databaseFactory');
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _initDatabase();

  FlutterError.onError = (details) {
    debugPrint('FLUTTER ERROR: ${details.exceptionAsString()}');
    debugPrint(details.stack?.toString());
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('UNCAUGHT ERROR: $error');
    debugPrint(stack.toString());
    return true;
  };

  debugPrint('DEBUG main: step1 binding+desktop done');
  // Muat dotenv (.env) secara opsional agar tidak crash bila .env belum ada.
  // Fallback ke .env.local bila .env tidak menyediakan konfigurasi Supabase.
  bool loadedAny = false;
  bool supabaseKeysPresent() {
    if (!loadedAny) return false;
    return (dotenv.env['SUPABASE_URL'] ?? '').isNotEmpty ||
        (dotenv.env['SUPABASE_PUBLISHABLE_KEY'] ?? '').isNotEmpty ||
        (dotenv.env['SUPABASE_ANON_KEY'] ?? '').isNotEmpty;
  }

  // File env dibaca via rootBundle asset (web) atau file system (native).
  // `.env` adalah asset kanonik; `.env.local` dipakai sebagai fallback bila
  // `.env` tidak menyediakan key Supabase.
  try {
    await dotenv.load(fileName: ".env", isOptional: true);
    loadedAny = true;
  } catch (_) {
    // .env belum ada; coba fallback.
  }
  if (!supabaseKeysPresent()) {
    try {
      await dotenv.load(fileName: ".env.local", isOptional: true);
      loadedAny = true;
    } catch (_) {
      // .env.local pun belum ada; tetap mode offline.
    }
  }
  if (supabaseKeysPresent()) {
    debugPrint('DEBUG main: supabase config loaded');
  } else {
    debugPrint('DEBUG main: supabase config MISSING -> offline mode');
  }
  debugPrint('DEBUG main: step2 dotenv done');

  // Coba inisialisasi Supabase (opsional). Bila belum dikonfigurasi,
  // aplikasi tetap berjalan pada mode lokal SQLite tanpa error.
  try {
    await SupabaseService.initialize();
  } catch (e) {
    debugPrint('DEBUG main: supabase initialize GAGAL -> offline mode: $e');
  }
  debugPrint('DEBUG main: step3 supabase done');

  await NotificationService().init();
  await NotificationService().requestPermission();
  debugPrint('DEBUG main: step4 notification done');
  runApp(const MotoCareApp());
  debugPrint('DEBUG main: step5 runApp done');
}

class MotoCareApp extends StatelessWidget {
  const MotoCareApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MotoCare',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('id', 'ID'),
        Locale('en', 'US'),
      ],
      home: const SplashScreen(),
    );
  }
}
