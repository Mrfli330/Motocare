import 'package:motocare/data/database/database_helper.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/services/auth_service.dart';
import 'package:motocare/services/mode_service.dart';
import 'package:motocare/services/supabase_auth_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Hasil UnifiedAuthService.
class UnifiedAuthResult {
  final bool success;
  final UserModel? user;
  final String? message;
  final bool online;

  const UnifiedAuthResult._({
    required this.success,
    this.user,
    this.message,
    this.online = false,
  });

  factory UnifiedAuthResult.ok(UserModel user, {required bool online}) =>
      UnifiedAuthResult._(success: true, user: user, online: online);

  factory UnifiedAuthResult.fail(String message) =>
      UnifiedAuthResult._(success: false, message: message);
}

/// Orkestrasi autentikasi online (Supabase) + offline (SQLite).
///
/// Aturan:
/// - Supabase adalah sumber kebenaran online. Login dicoba ke Supabase lebih
///   dulu bila terkonfigurasi.
/// - SQLite tetap dipertahankan sebagai cache lokal dan sumber data fitur
///   lama (riwayat servis, pengingat, laporan). Akun SQLite dicerminkan dari
///   akun online dengan hash bcrypt — bukan plaintext — sehingga login offline
///   tetap bisa dipakai bila jaringan unavailable.
/// - Registrasi online tetap membuat recovery code lokal (mekanisme lama)
///   sehingga reset password lokal tidak hilang.
class UnifiedAuthService {
  UnifiedAuthService._({
    AuthService? localAuth,
    SupabaseAuthService? supabaseAuth,
    ModeService? modeService,
  }) : _localAuth = localAuth ?? AuthService(),
       _supabaseAuth = supabaseAuth ?? SupabaseAuthService.instance,
       _modeService = modeService ?? ModeService.instance;

  static final UnifiedAuthService instance = UnifiedAuthService._();

  final AuthService _localAuth;
  final SupabaseAuthService _supabaseAuth;
  final ModeService _modeService;

  bool get isOnlineAvailable => _supabaseAuth.isConfigured;

  /// Registrasi akun baru.
  ///
  /// Registrasi publik selalu menggunakan role 'user'.
  /// Role owner hanya boleh diberikan melalui jalur tepercaya.
  Future<UnifiedAuthResult> register({
    required String fullName,
    required String email,
    required String password,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    const publicRole = 'user';

    UserModel? localUser;

    try {
      localUser = await _localAuth.registerUser(
        fullName: fullName,
        email: normalizedEmail,
        password: password,
      );
    } catch (_) {
      // Email mungkin sudah ada di SQLite.
      localUser = null;
    }

    if (isOnlineAvailable) {
      try {
        await _supabaseAuth.signUp(
          email: normalizedEmail,
          password: password,
          fullName: fullName,
        );
      } on AuthException catch (e) {
        final msg = e.message.toLowerCase();

        if (!msg.contains('already registered') &&
            !msg.contains('already been registered') &&
            !msg.contains('user already registered')) {
          return UnifiedAuthResult.fail(e.message);
        }
      } catch (e) {
        return UnifiedAuthResult.fail('Gagal registrasi online: $e');
      }
    }

    if (localUser == null) {
      final existing = await _loadLocalUserByEmail(normalizedEmail);

      if (existing == null) {
        return UnifiedAuthResult.fail(
          'Registrasi gagal. Silakan coba lagi.',
        );
      }

      // Jangan kembalikan hash recovery code yang tersimpan di SQLite ke UI.
      localUser = existing.copyWith(recoveryCode: () => null);
    } else {
      await _updateLocalRoles(localUser.id!, publicRole);
      localUser = localUser.copyWith(roles: [publicRole]);
    }

    return UnifiedAuthResult.ok(
      localUser,
      online: isOnlineAvailable,
    );
  }

  /// Login menggunakan Supabase terlebih dahulu.
  /// SQLite digunakan ketika Supabase tidak tersedia atau terjadi
  /// kegagalan non-autentikasi, seperti gangguan jaringan.
  Future<UnifiedAuthResult> login({
    required String email,
    required String password,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();

    if (isOnlineAvailable) {
      try {
        final res = await _supabaseAuth.signIn(
          email: normalizedEmail,
          password: password,
        );

        final authUser = res.user;

        if (authUser != null && res.session != null) {
          final profile = await _supabaseAuth.getProfile(authUser.id);
          final roles = _rolesFromProfile(profile);

          final local = await _ensureLocalMirror(
            email: normalizedEmail,
            fullName:
                profile?['full_name'] as String? ?? authUser.email ?? '',
            roles: roles,
            password: password,
          );

          if (local != null) {
            await _modeService.saveOnlineSession(
              userId: authUser.id,
              email: normalizedEmail,
              roles: roles,
            );

            return UnifiedAuthResult.ok(local, online: true);
          }
        }
      } on AuthException catch (e) {
        // Jangan menggunakan password SQLite untuk melewati
        // penolakan autentikasi dari Supabase.
        return UnifiedAuthResult.fail(e.message);
      } catch (_) {
        // Kegagalan non-auth dapat menggunakan login lokal.
      }
    }

    // Login lokal hanya digunakan ketika Supabase tidak tersedia
    // atau terjadi kegagalan non-auth.
    final local = await _localAuth.loginWithResult(
      normalizedEmail,
      password,
    );

    switch (local.status) {
      case LoginResultStatus.success:
        final user = local.user!;
        await _modeService.saveLoginSession(user);

        return UnifiedAuthResult.ok(
          user,
          online: false,
        );

      case LoginResultStatus.emailNotRegistered:
        return UnifiedAuthResult.fail(
          'Anda belum memiliki akun MotoCare. Silakan registrasi terlebih dahulu.',
        );

      case LoginResultStatus.wrongPassword:
        return UnifiedAuthResult.fail(
          'Password yang Anda masukkan salah.',
        );
    }
  }

  /// Logout: bersihkan session online Supabase dan session lokal.
  Future<void> logout() async {
    if (isOnlineAvailable) {
      try {
        await _supabaseAuth.signOut();
      } catch (_) {
        // Abaikan error jaringan saat logout.
      }
    }

    await _modeService.clearSession();
  }

  /// Memulihkan session online atau offline.
  Future<UnifiedAuthResult> restoreSession() async {
    final onlineId = await _modeService.getOnlineUserId();

    if (isOnlineAvailable && onlineId != null) {
      try {
        final session = await _supabaseAuth.refreshSession();
        final authUser = _supabaseAuth.currentUser;

        if (session != null && authUser != null) {
          final profile = await _supabaseAuth.getProfile(authUser.id);
          final roles = _rolesFromProfile(profile);

          final email = authUser.email ?? '';

          UserModel? local = await _loadLocalUserByEmail(email);

          local ??= await _localAuth.registerUser(
            fullName: profile?['full_name'] as String? ?? 'Pengguna',
            email: email,
            password:
                'motocare_online_only_${DateTime.now().microsecondsSinceEpoch}',
          );

          final updated = local?.copyWith(roles: roles);

          if (updated != null) {
            await _modeService.saveOnlineSession(
              userId: authUser.id,
              email: email,
              roles: roles,
            );

            return UnifiedAuthResult.ok(
              updated,
              online: true,
            );
          }
        }
      } catch (_) {
        // Gagal refresh atau koneksi: lanjutkan pengecekan lokal.
      }
    }

    // Fallback ke session lokal SQLite.
    final localUser = await _localAuth.getCurrentUser();

    if (localUser != null) {
      return UnifiedAuthResult.ok(
        localUser,
        online: false,
      );
    }

    return UnifiedAuthResult.fail('No active session');
  }

  /// Memeriksa session online Supabase.
  Future<bool> hasOnlineSession() async {
    if (!isOnlineAvailable) return false;

    if (_supabaseAuth.currentSession != null) {
      return true;
    }

    final session = await _supabaseAuth.refreshSession();

    return session != null;
  }

  // --- Helper internal ---

  List<String> _rolesFromProfile(Map<String, dynamic>? profile) {
    final raw = profile?['roles'] as String?;

    if (raw == null || raw.isEmpty) {
      return const ['user'];
    }

    return raw
        .split(',')
        .map((r) => r.trim())
        .where((r) => r.isNotEmpty)
        .toList();
  }

  Future<UserModel?> _loadLocalUserByEmail(String email) async {
    final db = await DatabaseHelper.instance.database;

    final rows = await db.query(
      'users',
      where: 'LOWER(email) = ?',
      whereArgs: [email.toLowerCase()],
      limit: 1,
    );

    if (rows.isEmpty) {
      return null;
    }

    return UserModel.fromMap(rows.first);
  }

  Future<void> _updateLocalRoles(int userId, String role) async {
    final db = await DatabaseHelper.instance.database;

    await db.update(
      'users',
      {'roles': role},
      where: 'id = ?',
      whereArgs: [userId],
    );
  }

  /// Memastikan akun online memiliki data mirror di SQLite.
  Future<UserModel?> _ensureLocalMirror({
    required String email,
    required String fullName,
    required List<String> roles,
    required String password,
  }) async {
    final existing = await _loadLocalUserByEmail(email);

    if (existing != null) {
      await _updateLocalRoles(
        existing.id!,
        roles.join(','),
      );

      // Jangan kembalikan hash recovery_code yang tersimpan di SQLite sebagai plaintext.
      return existing.copyWith(
        fullName: existing.fullName,
        roles: roles,
        recoveryCode: () => null,
      );
    }

    try {
      final created = await _localAuth.registerUser(
        fullName: fullName.isEmpty ? 'Pengguna' : fullName,
        email: email,
        password: password,
      );

      if (created == null || created.id == null) {
        return null;
      }

      await _updateLocalRoles(
        created.id!,
        roles.join(','),
      );

      return created.copyWith(roles: roles);
    } catch (_) {
      return null;
    }
  }
}