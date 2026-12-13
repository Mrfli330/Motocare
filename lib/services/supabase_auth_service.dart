import 'package:motocare/services/supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Wrapper autentikasi Supabase (Auth + profil) untuk fitur online.
///
/// Digunakan sebagai **jalur online** di samping `AuthService` (offline/SQLite).
/// Semua operasi auth berjalan melalui Supabase Auth; profil User/Owner
/// ditangani otomatis oleh trigger `handle_new_user` pada tabel `profiles`.
class SupabaseAuthService {
  SupabaseAuthService._();

  static final SupabaseAuthService instance = SupabaseAuthService._();

  SupabaseService get _supabase => SupabaseService.instance!;

  /// Apakah Supabase sudah dikonfigurasi dan siap digunakan?
  bool get isConfigured => SupabaseService.instance != null;

  /// Session saat ini (null jika belum login).
  Session? get currentSession => _supabase.client.auth.currentSession;

  /// User Auth saat ini (null jika belum login).
  User? get currentUser => _supabase.client.auth.currentUser;

  /// Stream perubahan session (dipakai untuk pemantauan logout otomatis).
  Stream<AuthState> get authStateChanges =>
      _supabase.client.auth.onAuthStateChange;

  /// Registrasi akun baru di Supabase Auth + insert profil ke `profiles`.
  ///
  /// Keamanan (ISSUE-03): registrasi publik SELALU menghasilkan role `user`
  /// di `profiles`. Parameter role sengaja TIDAK dikirim ke Supabase —
  /// `raw_user_meta_data` adalah input klien yang tidak tepercaya dan saat ini
  /// oleh trigger `handle_new_user()` disalin ke `profiles.roles`. Dengan
  /// tidak mengirim `roles`, nilai default `'user'` yang dipakai trigger.
  /// Role `owner` hanya boleh diberikan lewat provisioning server-side
  /// (bukan dari metadata registrasi publik).
  ///
  /// [fullName] disimpan di metadata supabase agar trigger profil bisa
  /// mengisi `profiles.full_name` dan `profiles.email`.
  Future<AuthResponse> signUp({
    required String email,
    required String password,
    required String fullName,
  }) async {
    if (!isConfigured) {
      throw Exception(
        'Supabase belum dikonfigurasi. Isi .env terlebih dahulu.',
      );
    }
    return _supabase.client.auth.signUp(
      email: email.trim(),
      password: password,
      data: {'full_name': fullName.trim()},
    );
  }

  /// Login dengan email & password via Supabase Auth.
  Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) async {
    if (!isConfigured) {
      throw Exception(
        'Supabase belum dikonfigurasi. Isi .env terlebih dahulu.',
      );
    }
    return _supabase.client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  /// Logout dari Supabase (bersihkan session online).
  Future<void> signOut() async {
    if (!isConfigured) return;
    await _supabase.client.auth.signOut();
  }

  /// Apakah ada session online yang aktif?
  bool get hasValidSession => currentSession != null;

  /// Refresh session yang tersimpan (dipakai saat inisialisasi aplikasi).
  Future<Session?> refreshSession() async {
    if (!isConfigured) return null;
    try {
      final res = await _supabase.client.auth.refreshSession();
      return res.session;
    } on AuthException catch (_) {
      return null;
    }
  }

  /// Ambil profil dari tabel `profiles` berdasarkan id auth user.
  Future<Map<String, dynamic>?> getProfile(String userId) async {
    if (!isConfigured) return null;
    final res = await _supabase.client
        .from('profiles')
        .select()
        .eq('id', userId)
        .single();
    return res;
  }

  /// Update profil milik sendiri (nama, telepon, avatar).
  ///
  /// `roles` TIDAK dapat diubah dari client (ISSUE-03). Role ditetapkan
  /// lewat onboarding bengkel server-validated (`workshops.owner_id` /
  /// `workshop_members`), bukan melalui update profil biasa. Kolom `roles`
  /// dilindungi dengan hanya mengirim kolom yang diizinkan.
  Future<void> updateProfile({
    required String userId,
    String? fullName,
    String? phoneNumber,
    String? avatarUrl,
  }) async {
    if (!isConfigured) return;
    final updates = <String, dynamic>{};
    if (fullName != null) updates['full_name'] = fullName;
    if (phoneNumber != null) updates['phone_number'] = phoneNumber;
    if (avatarUrl != null) updates['avatar_url'] = avatarUrl;
    if (updates.isEmpty) return;
    updates['updated_at'] = DateTime.now().toUtc().toIso8601String();

    await _supabase.client.from('profiles').update(updates).eq('id', userId);
  }

  /// Reset password melalui email (mengirim email reset dari Supabase).
  Future<void> resetPasswordEmail(String email) async {
    if (!isConfigured) throw Exception('Supabase belum dikonfigurasi.');
    await _supabase.client.auth.resetPasswordForEmail(email.trim());
  }
}

/// Status hasil login gabungan (online Supabase / offline SQLite).
enum UnifiedLoginStatus {
  success,
  emailNotRegistered,
  wrongPassword,
  supabaseUnavailable,
}

/// Hasil login gabungan agar UI tidak perlu tahu backend mana yang dipakai.
class UnifiedLoginResult {
  final UnifiedLoginStatus status;
  final Map<String, dynamic>? profile; // profil online (Supabase) atau null
  final int? localUserId; // id user SQLite lokal (untuk kompatibilitas lama)
  final String? message;
  final String? newRecoveryCode;

  const UnifiedLoginResult._(
    this.status, {
    this.profile,
    this.localUserId,
    this.message,
    this.newRecoveryCode,
  });

  factory UnifiedLoginResult.successOnline(Map<String, dynamic> profile) =>
      UnifiedLoginResult._(UnifiedLoginStatus.success, profile: profile);

  factory UnifiedLoginResult.successOffline(
    int localUserId, {
    String? newRecoveryCode,
  }) => UnifiedLoginResult._(
    UnifiedLoginStatus.success,
    localUserId: localUserId,
    newRecoveryCode: newRecoveryCode,
  );

  factory UnifiedLoginResult.emailNotRegistered() => const UnifiedLoginResult._(
    UnifiedLoginStatus.emailNotRegistered,
    message: 'Email belum terdaftar. Silakan registrasi terlebih dahulu.',
  );

  factory UnifiedLoginResult.wrongPassword() => const UnifiedLoginResult._(
    UnifiedLoginStatus.wrongPassword,
    message: 'Password salah.',
  );

  factory UnifiedLoginResult.supabaseUnavailable() =>
      const UnifiedLoginResult._(
        UnifiedLoginStatus.supabaseUnavailable,
        message: 'Supabase belum dikonfigurasi. Jalankan offline.',
      );

  bool get isOnline => profile != null;
  bool get isOffline => localUserId != null;
}
