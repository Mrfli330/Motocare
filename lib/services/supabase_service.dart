import 'dart:async';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Pembungkus koneksi Supabase.
///
/// Konfigurasi diambil dari variabel lingkungan (`.env`) yang dibaca via
/// `flutter_dotenv`. Bila belum dikonfigurasi, aplikasi berjalan pada mode
/// **offline/local-only** (SQLite existing) tanpa error fatal.
class SupabaseService {
  SupabaseService._(this._client);

  final SupabaseClient _client;

  static SupabaseService? _instance;
  static Future<SupabaseService>? _initialization;

  static SupabaseService? get instance => _instance;

  bool get isConfigured => _instance != null;

  /// Inisialisasi Supabase. Idempotent.
  static Future<SupabaseService> initialize() async {
    if (_instance != null) return _instance!;
    if (_initialization != null) return _initialization!;

    _initialization = _doInitialize();
    final result = await _initialization!;
    _instance = result;
    return result;
  }

  static Future<SupabaseService> _doInitialize() async {
    final url = dotenv.env['SUPABASE_URL'] ?? '';
    // Kunci publishable/anon. Nama `SUPABASE_PUBLISHABLE_KEY` dipakai
    // .env.example; dukung nama lama SUPABASE_ANON_KEY.
    final anonKey =
        dotenv.env['SUPABASE_PUBLISHABLE_KEY'] ??
        dotenv.env['SUPABASE_ANON_KEY'] ??
        '';

    // Bila belum ada konfigurasi, jangan inisialisasi Supabase sama sekali.
    // Aplikasi tetap jalan pada mode offline (SQLite).
    if (url.isEmpty || anonKey.isEmpty) {
      assert(() {
        // ignore: avoid_print
        print(
          'Supabase belum dikonfigurasi. Jalankan flutter run dengan .env.',
        );
        return true;
      }());
      throw const SupabaseNotConfiguredException();
    }

    // Gunakan Supabase.initialize() (supabase_flutter) agar session persisten
    // dan recovery session otomatis berjalan (shared prefs / localStorage web).
    // Ini juga menyetel default pkceAsyncStorage + localStorage, sehingga
    // asyncStorage error tidak muncul.
    final supabase = await Supabase.initialize(
      url: url,
      publishableKey: anonKey,
      authOptions: const FlutterAuthClientOptions(
        authFlowType: AuthFlowType.pkce,
        detectSessionInUri: true,
      ),
    );
    final client = supabase.client;

    final instance = SupabaseService._(client);

    try {
      await client.auth.refreshSession();
    } catch (_) {
      // Session tidak ada; bukan error fatal.
    }

    _instance = instance;
    return instance;
  }

  SupabaseClient get client => _client;

  /// Auth Supabase — dipakai oleh service autentikasi Supabase.
  GoTrueClient get auth => _client.auth;
}

/// Di-*thrown bila aplikasi dipanggil tanpa `.env` / tanpa key Supabase.
class SupabaseNotConfiguredException implements Exception {
  const SupabaseNotConfiguredException();

  @override
  String toString() =>
      'Supabase not configured: isi SUPABASE_URL dan SUPABASE_ANON_KEY di .env';
}
