import "dart:convert";
import "dart:math";

import "package:flutter/foundation.dart";
import "package:motocare/services/mode_service.dart";

import "package:crypto/crypto.dart";
import "package:bcrypt/bcrypt.dart";
import "package:shared_preferences/shared_preferences.dart";
import "package:motocare/data/database/database_helper.dart";
import "package:motocare/data/models/user_model.dart";
import "package:motocare/services/device_auth_service.dart";

/// Status hasil login untuk membedakan email belum terdaftar vs password salah.
enum LoginResultStatus { success, emailNotRegistered, wrongPassword }

String _bcryptHashCost10(String value) =>
    BCrypt.hashpw(value, BCrypt.gensalt(logRounds: 10));

String _bcryptHashCost4(String value) =>
    BCrypt.hashpw(value, BCrypt.gensalt(logRounds: 4));

bool _bcryptCheck((String, String) args) => BCrypt.checkpw(args.$1, args.$2);

/// Hasil terperinci dari percobaan login.
class LoginResult {
  final LoginResultStatus status;
  final UserModel? user;
  final String? message;

  /// Recovery code PLAINTEXT baru yang harus ditampilkan kepada pengguna
  /// saat login akun lama (null jika akun sudah punya recovery code atau
  /// ini bukan login sukses).
  final String? newRecoveryCode;

  const LoginResult._(
    this.status, {
    this.user,
    this.message,
    this.newRecoveryCode,
  });

  factory LoginResult.success(UserModel user, {String? newRecoveryCode}) =>
      LoginResult._(
        LoginResultStatus.success,
        user: user,
        newRecoveryCode: newRecoveryCode,
      );

  factory LoginResult.emailNotRegistered() => const LoginResult._(
    LoginResultStatus.emailNotRegistered,
    message: "Anda belum memiliki akun MotoCare. Silakan registrasi terlebih dahulu.",
  );

  factory LoginResult.wrongPassword() => const LoginResult._(
    LoginResultStatus.wrongPassword,
    message: "Password yang Anda masukkan salah.",
  );
}

class AuthService {
  /// Wrapper MethodChannel ke native Android untuk verifikasi kriptografi
  /// perangkat (BiometricPrompt + CryptoObject pada Android Keystore).
  final DeviceAuthService _deviceAuthService;

  AuthService({DeviceAuthService? deviceAuthService})
    : _deviceAuthService = deviceAuthService ?? DeviceAuthService();

  /// SHA-256 tanpa salt — hanya untuk VERIFIKASI akun lama (legacy).
  /// Tidak dipakai lagi untuk membuat hash baru.
  String _legacySha256Hash(String password) {
    final bytes = utf8.encode(password);
    final digest = sha256.convert(bytes);
    return digest.toString();
  }

  /// Hash password dengan bcrypt di background isolate agar UI thread tidak freeze.
  Future<String> _hashPasswordBcrypt(String password) {
    return compute(_bcryptHashCost10, password);
  }

  /// Verifikasi password terhadap hash yang tersimpan.
  /// Mendukung dua format:
  ///   - bcrypt: hash diawali `$2b$` atau `$2a$` (salt tertanam, dijalankan di isolate).
  ///   - Legacy SHA-256: hash hex 64 karakter (tanpa salt).
  Future<bool> _verifyPassword(String password, String storedHash) async {
    if (storedHash.startsWith(r'$2b$') || storedHash.startsWith(r'$2a$')) {
      return compute(_bcryptCheck, (password, storedHash));
    }
    // Legacy SHA-256 (tanpa salt) — verifikasi untuk mendukung akun lama.
    return _legacySha256Hash(password) == storedHash;
  }

  /// Upgrade hash legacy SHA-256 ke bcrypt setelah login berhasil.
  /// Dipanggil otomatis saat login dengan akun yang masih memakai hash lama.
  /// Tidak ada perubahan data selain hash password — semua field lain utuh.
  Future<void> _upgradePasswordToBcrypt(int userId, String password) async {
    final db = await DatabaseHelper.instance.database;
    final newBcryptHash = await _hashPasswordBcrypt(password);
    await db.update(
      "users",
      {"password_hash": newBcryptHash},
      where: "id = ?",
      whereArgs: [userId],
    );
  }

  /// Membuat recovery code unik: 8 karakter alfanumerik tanpa huruf/angka
  /// yang mirip (I, O, 0, 1 dikecualikan).
  String _generateRecoveryCode() {
    const chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
    final rnd = Random.secure();
    return List.generate(8, (_) => chars[rnd.nextInt(chars.length)]).join();
  }

  /// Normalisasi email agar pengecekan keunikan & login konsisten:
  /// spasi di tepi dihapus dan huruf besar/kecil disamakan.
  String _normalizeEmail(String email) => email.trim().toLowerCase();

  /// Hash recovery code dengan bcrypt (cost 4) di background isolate.
  Future<String> _hashRecoveryCode(String code) {
    return compute(_bcryptHashCost4, code);
  }

  /// Verifikasi recovery code input terhadap hash bcrypt yang tersimpan.
  /// Mendukung migrasi: jika hash lama masih plaintext 8-karakter (akun
  /// yang dibuat sebelum migrasi v11), bandingkan langsung dengan
  /// normalisasi. Jika hash bcrypt ($2...), verifikasi dengan BCrypt.checkpw di isolate.
  Future<bool> _verifyRecoveryCodeHash(String input, String stored) async {
    if (stored.startsWith(r'$2b$') || stored.startsWith(r'$2a$')) {
      return compute(_bcryptCheck, (input, stored));
    }
    // Legacy: plaintext recovery code (sebelum migrasi v11).
    // Normalisasi kedua sisi dan bandingkan.
    return _normalizeRecoveryCode(input) == _normalizeRecoveryCode(stored);
  }

  /// Normalisasi recovery code untuk penyimpanan: huruf besar, tanpa spasi/dash.
  String _canonicalRecoveryCode(String code) =>
      code.replaceAll(RegExp(r'[\s\-]'), '').toUpperCase();

  /// Alias kompatibilitas agar pemanggilan lama tetap bekerja.
  String _normalizeRecoveryCode(String code) => _canonicalRecoveryCode(code);

  Future<UserModel?> registerUser({
    required String fullName,
    required String email,
    required String password,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final normalizedEmail = _normalizeEmail(email);

    // Validasi format email secara wajar sebelum operasi database.
    // Tidak mensyaratkan email aktif/verifikasi online.
    final emailRegex = RegExp(r'^[\w\-\.\+]+@([\w\-]+\.)+[\w\-]{2,}$');
    if (!emailRegex.hasMatch(normalizedEmail)) {
      throw Exception("Format email tidak valid.");
    }

    // Gunakan LOWER(email) agar pengecekan juga mendeteksi akun lama yang
    // tersimpan dengan huruf kapital, serta mencegah akun duplikat.
    final existing = await db.query(
      "users",
      where: "LOWER(email) = ?",
      whereArgs: [normalizedEmail],
    );
    if (existing.isNotEmpty) {
      throw Exception(
        "Email ini sudah terdaftar. Silakan login menggunakan akun tersebut.",
      );
    }

    final hashedPassword = await _hashPasswordBcrypt(password);
    final recoveryCode = _generateRecoveryCode();
    final hashedRecoveryCode = await _hashRecoveryCode(recoveryCode);
    final now = DateTime.now().toIso8601String();

    // Di DB hanya simpan HASH recovery code, bukan kode asli.
    final user = UserModel(
      fullName: fullName.trim(),
      email: normalizedEmail,
      passwordHash: hashedPassword,
      recoveryCode: hashedRecoveryCode,
      roles: ["user"],
      createdAt: now,
    );

    final id = await db.insert("users", user.toMap());
    // Kembalikan kode ASLI (plaintext) agar UI bisa menampilkannya ke user
    // untuk disimpan. Setelah ini kode asli tidak lagi disimpan di DB.
    return UserModel(
      id: id,
      fullName: fullName.trim(),
      email: normalizedEmail,
      passwordHash: hashedPassword,
      recoveryCode: recoveryCode,
      roles: ["user"],
      createdAt: now,
    );
  }

  /// Login dengan hasil terperinci: membedakan email belum terdaftar
  /// dengan password salah. Tidak ada dashboard/redirect di sini;
  /// UI menentukan tujuan.
  Future<LoginResult> loginWithResult(String email, String password) async {
    final db = await DatabaseHelper.instance.database;
    final normalizedEmail = _normalizeEmail(email);

    // Ambil semua akun dengan email ini (perlu verifikasi hash secara manual
    // karena mendukung dua format: legacy SHA-256 dan bcrypt).
    final results = await db.query(
      "users",
      where: "LOWER(email) = ?",
      whereArgs: [normalizedEmail],
    );

    if (results.isEmpty) {
      return LoginResult.emailNotRegistered();
    }

    // Hanya boleh ada satu akun per email (UNIQUE constraint), tapi tetap
    // iterate untuk keamanan.
    final row = results.first;
    final storedHash = row["password_hash"] as String;

    if (!await _verifyPassword(password, storedHash)) {
      return LoginResult.wrongPassword();
    }

    // Upgrade otomatis: jika masih hash legacy SHA-256, migrasi ke bcrypt
    // agar login berikutnya lebih aman.
    final userId = row["id"] as int;
    final needsUpgrade =
        !storedHash.startsWith(r'$2b$') && !storedHash.startsWith(r'$2a$');
    if (needsUpgrade) {
      await _upgradePasswordToBcrypt(userId, password);
    }

    // Akun lama yang belum pernah punya recovery code (atau hash-nya kosong):
    // generate kode baru sekali, simpan hanya hash-nya, dan kembalikan kode
    // ASLI (plaintext) agar UI bisa menampilkannya ke pengguna.
    // Jika akun sudah punya recovery code hash, JANGAN generate ulang.
    String? newRecoveryCode;
    final storedRecoveryCode = row["recovery_code"] as String?;
    final hasStoredCode =
        storedRecoveryCode != null && storedRecoveryCode.isNotEmpty;

    if (!hasStoredCode) {
      final plaintext = _generateRecoveryCode();
      final hashedCode = await _hashRecoveryCode(plaintext);
      await db.update(
        "users",
        {"recovery_code": hashedCode},
        where: "id = ?",
        whereArgs: [userId],
      );
      newRecoveryCode = plaintext;
    }

    final user = UserModel.fromMap(row).copyWith(
      // Login biasa: user tidak perlu kode recovery plaintext di objek user.
      // Kode baru (jika ada) hanya dikirimkan via result.newRecoveryCode untuk
      // ditampilkan di dialog UI. Objek UserModel selalu null agar plaintext
      // tidak beredar di objek session user.
      recoveryCode: () => null,
    );
    await saveSession(user);
    return LoginResult.success(user, newRecoveryCode: newRecoveryCode);
  }

  /// API lama (kompatibel) — tetap mengembalikan null untuk kegagalan,
  /// tapi implementasi mendelegasikan ke [loginWithResult] sehingga
  /// semua upgrade & recovery code juga tetap berjalan.
  Future<UserModel?> login(String email, String password) async {
    final result = await loginWithResult(email, password);
    return result.user;
  }

  /// Cek apakah email terdaftar di sistem.
  Future<bool> isEmailRegistered(String email) async {
    final db = await DatabaseHelper.instance.database;
    final normalizedEmail = _normalizeEmail(email);
    final results = await db.query(
      "users",
      where: "LOWER(email) = ?",
      whereArgs: [normalizedEmail],
    );
    return results.isNotEmpty;
  }

  /// Verifikasi recovery code untuk email tertentu.
  /// Return true hanya jika akun ada DAN recovery code cocok.
  /// Tidak menggunakan email saja sebagai bukti kepemilikan; recovery
  /// code wajib benar.
  Future<bool> verifyRecoveryCode({
    required String email,
    required String recoveryCode,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final normalizedEmail = _normalizeEmail(email);
    final normalizedCode = _normalizeRecoveryCode(recoveryCode);

    if (normalizedCode.isEmpty) return false;

    final results = await db.query(
      "users",
      where: "LOWER(email) = ?",
      whereArgs: [normalizedEmail],
    );

    if (results.isEmpty) return false;

    final user = results.first;
    final userId = user["id"] as int;
    final attempts = user["failed_attempts"] as int? ?? 0;
    final lastFailed = user["last_failed_at"] as String?;

    // Cek lockout
    if (attempts >= 3 && lastFailed != null) {
      final lockoutUntil = DateTime.parse(lastFailed)
          .add(const Duration(minutes: 5));
      if (DateTime.now().isBefore(lockoutUntil)) {
        final remaining = lockoutUntil.difference(DateTime.now()).inMinutes + 1;
        throw Exception(
          "Terlalu banyak percobaan. Coba lagi dalam $remaining menit.",
        );
      } else {
        // Reset jika lockout sudah lewat
        await db.update(
          "users",
          {"failed_attempts": 0, "last_failed_at": null},
          where: "id = ?",
          whereArgs: [userId],
        );
      }
    }

    final storedCode = user["recovery_code"] as String?;
    if (storedCode == null || storedCode.isEmpty) return false;

    final valid = await _verifyRecoveryCodeHash(normalizedCode, storedCode);
    if (!valid) {
      await db.update(
        "users",
        {
          "failed_attempts": attempts + 1,
          "last_failed_at": DateTime.now().toIso8601String(),
        },
        where: "id = ?",
        whereArgs: [userId],
      );
    } else {
      // Reset counter upon success
      await db.update(
        "users",
        {"failed_attempts": 0, "last_failed_at": null},
        where: "id = ?",
        whereArgs: [userId],
      );
    }

    return valid;
  }

  /// Cari userId berdasarkan email (normalized). Null jika email tidak terdaftar.
  Future<int?> findUserIdByEmail(String email) async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query(
      "users",
      columns: ["id"],
      where: "LOWER(email) = ?",
      whereArgs: [_normalizeEmail(email)],
    );
    if (rows.isEmpty) return null;
    return rows.first["id"] as int?;
  }

  /// Reset password via recovery code PER-PERANGKAT.
  ///
  /// Alur (Tahap 3):
  /// 1. Verifikasi recovery code perangkat (hash bcrypt cost 10 di
  ///    user_devices) — ini bukti kepemilikan perangkat.
  /// 2. Verifikasi autentikasi kriptografi Android (BiometricPrompt +
  ///    CryptoObject mendekripsi encrypted_recovery_secret); payload harus
  ///    cocok (user_id/device_id/purpose/versi). Gagal bila perangkat tidak
  ///    terdaftar, dicabut, kunci tidak ada, atau autentikasi dibatalkan.
  /// 3. Update password_hash (bcrypt cost 10) + rotasi recovery code perangkat
  ///    (invalidasi kode lama).
  /// 4. Tidak menyentuh users.recovery_code (legacy mechanism preserved) dan
  ///    tidak menyentuh perangkat lain (rotasi hanya alias ini).
  /// 5. Kembalikan newRecoveryCodeDevice plaintext untuk ditampilkan sekali.
  Future<String> resetPasswordWithDeviceRecovery({
    required String email,
    required String alias,
    required String deviceId,
    required String deviceRecoveryCode,
    required String encryptedRecoverySecret,
    required String newPassword,
  }) async {
    if (newPassword.length < 6) {
      throw Exception("Password baru minimal 6 karakter.");
    }

    final db = await DatabaseHelper.instance.database;
    final normalizedEmail = _normalizeEmail(email);

    final userRow = await db.query(
      "users",
      where: "LOWER(email) = ?",
      whereArgs: [normalizedEmail],
    );
    if (userRow.isEmpty) {
      throw Exception("Email tidak terdaftar di perangkat ini.");
    }
    final userId = userRow.first["id"] as int;

    // Perangkat harus terdaftar & belum dicabut di DB sebelum kode divalidasi.
    final deviceRow = await db.query(
      "user_devices",
      where: "user_id = ? AND keystore_alias = ? AND is_revoked = 0",
      whereArgs: [userId, alias],
    );
    if (deviceRow.isEmpty) {
      throw Exception("Perangkat tidak terdaftar atau sudah dicabut.");
    }

    final valid = await verifyDeviceRecoveryCode(
      userId: userId,
      alias: alias,
      recoveryCode: deviceRecoveryCode,
    );
    if (!valid) {
      throw Exception("Kode pemulihan perangkat tidak sesuai.");
    }

    // Autentikasi kriptografi Android: BiometricPrompt + CryptoObject harus
    // berhasil membuka encrypted_recovery_secret sebelum password diubah.
    final cryptoVerified = await _deviceAuthService.authenticateDecrypt(
      userId: userId,
      deviceId: deviceId,
      alias: alias,
      encryptedRecoverySecret: encryptedRecoverySecret,
    );
    if (cryptoVerified["ok"] != true) {
      throw Exception("Autentikasi perangkat gagal. Password tidak diubah.");
    }

    final newHashedPassword = await _hashPasswordBcrypt(newPassword);
    final newDeviceCode = _generateRecoveryCode();
    final newDeviceCodeHash = await _hashRecoveryCodeCost10(newDeviceCode);

    await db.transaction((txn) async {
      final userCount = await txn.update(
        "users",
        {"password_hash": newHashedPassword},
        where: "id = ?",
        whereArgs: [userId],
      );
      if (userCount == 0) {
        throw Exception("Gagal memperbarui password.");
      }
      // Rotasi hanya perangkat ini (alias + user_id); perangkat lain utuh.
      await txn.update(
        "user_devices",
        {"recovery_code_hash": newDeviceCodeHash},
        where: "user_id = ? AND keystore_alias = ?",
        whereArgs: [userId, alias],
      );
    });

    return newDeviceCode;
  }

  /// Reset password menggunakan recovery code.
  ///
  /// Alur:
  /// 1. Verifikasi recovery code lama (bcrypt hash, kompatibel legacy).
  /// 2. Generate recovery code BARU secara acak aman.
  /// 3. Dalam transaksi DB: update password_hash (bcrypt) + ganti
  ///    recovery_code dengan hash kode baru (invalidasi kode lama),
  ///    tanpa menyentuh email, nama, role, ID, atau data lain.
  /// 4. Kembalikan [newRecoveryCode] sebagai recovery code PLAINTEXT
  ///    baru agar UI menampilkannya; kode lama sudah tidak valid.
  Future<String> resetPassword({
    required String email,
    required String recoveryCode,
    required String newPassword,
  }) async {
    if (newPassword.length < 6) {
      throw Exception("Password baru minimal 6 karakter.");
    }

    final db = await DatabaseHelper.instance.database;
    final normalizedEmail = _normalizeEmail(email);

    final isCodeValid = await verifyRecoveryCode(
      email: normalizedEmail,
      recoveryCode: recoveryCode,
    );

    if (!isCodeValid) {
      throw Exception(
        "Email atau Kode Pemulihan tidak sesuai. Silakan coba lagi.",
      );
    }

    final newHashedPassword = await _hashPasswordBcrypt(newPassword);
    final newRecoveryCode = _generateRecoveryCode();
    final newRecoveryCodeHash = await _hashRecoveryCode(newRecoveryCode);

    // Transaksi atomik: password + rotasi recovery code dalam satu commit,
    // agar tidak ada state separuh yang membuat data tidak konsisten.
    // Jika error di tengah jalan, transaksi rollback -> password & kode lama tetap.
    await db.transaction((txn) async {
      final count = await txn.update(
        "users",
        {
          "password_hash": newHashedPassword,
          "recovery_code": newRecoveryCodeHash,
        },
        where: "LOWER(email) = ?",
        whereArgs: [normalizedEmail],
      );
      if (count == 0) {
        throw Exception("Gagal memperbarui password. Akun tidak ditemukan.");
      }
    });

    return newRecoveryCode;
  }

  /// Menghasilkan / mengambil recovery code untuk user (jika belum ada).
  /// Jika sudah ada hash recovery code, kembalikan kode asli yang sudah
  /// tersimpan (tanpa membuat baru berulang). Jika belum ada, generate
  /// kode baru, simpan HASH-nya, dan kembalikan kode asli untuk ditampilkan.
  Future<String> getOrGenerateRecoveryCode(int userId) async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query("users", where: "id = ?", whereArgs: [userId]);
    if (rows.isEmpty) throw Exception("User tidak ditemukan.");

    final stored = rows.first["recovery_code"] as String?;
    if (stored != null && stored.isNotEmpty) {
      // Tidak bisa mengekstrak kode asli dari hash; pemanggil harus tahu
      // bahwa kode lama tidak bisa ditampilkan lagi (hanya hash yang tersimpan).
      throw Exception(
        "Akun ini sudah memiliki recovery code. Gunakan kode lama untuk reset.",
      );
    }

    final newCode = _generateRecoveryCode();
    final newCodeHash = await _hashRecoveryCode(newCode);
    await db.update(
      "users",
      {"recovery_code": newCodeHash},
      where: "id = ?",
      whereArgs: [userId],
    );
    return newCode;
  }

  // --- PER-DEVICE RECOVERY CODE (Stage 3) ---

  /// Hash recovery code perangkat dengan bcrypt (cost 10) di background isolate.
  Future<String> _hashRecoveryCodeCost10(String code) {
    return compute(_bcryptHashCost10, code);
  }

  /// Verifikasi recovery code perangkat terhadap hash bcrypt cost 10 di isolate.
  Future<bool> _verifyDeviceRecoveryCode(String input, String storedHash) {
    return compute(_bcryptCheck, (input, storedHash));
  }

  /// Membuat recovery code untuk perangkat yang sudah terdaftar.
  /// Plaintext dikembalikan sekali untuk UI; DB hanya menyimpan hash.
  Future<String> generateDeviceRecoveryCode({
    required int userId,
    required String alias,
  }) async {
    final db = await DatabaseHelper.instance.database;

    final row = await db.query(
      "user_devices",
      columns: ["id", "recovery_code_hash"],
      where: "user_id = ? AND keystore_alias = ?",
      whereArgs: [userId, alias],
    );
    if (row.isEmpty) throw Exception("Perangkat tidak terdaftar.");

    if (row.first["recovery_code_hash"] != null) {
      throw Exception("Perangkat ini sudah memiliki recovery code.");
    }

    final newCode = _generateRecoveryCode();
    final newCodeHash = await _hashRecoveryCodeCost10(newCode);
    await db.update(
      "user_devices",
      {"recovery_code_hash": newCodeHash},
      where: "user_id = ? AND keystore_alias = ?",
      whereArgs: [userId, alias],
    );
    return newCode;
  }

  /// Verifikasi recovery code perangkat (dengan rate limiting lockout 3x/5 menit).
  Future<bool> verifyDeviceRecoveryCode({
    required int userId,
    required String alias,
    required String recoveryCode,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final normalizedCode = _normalizeRecoveryCode(recoveryCode);

    final row = await db.query(
      "user_devices",
      columns: ["recovery_code_hash", "failed_attempts", "last_failed_at"],
      where: "user_id = ? AND keystore_alias = ?",
      whereArgs: [userId, alias],
    );

    if (row.isEmpty || row.first["recovery_code_hash"] == null) return false;

    final device = row.first;
    final attempts = device["failed_attempts"] as int? ?? 0;
    final lastFailed = device["last_failed_at"] as String?;

    // Cek lockout (3x salah => kunci 5 menit)
    if (attempts >= 3 && lastFailed != null) {
      final lockoutUntil = DateTime.parse(lastFailed)
          .add(const Duration(minutes: 5));
      if (DateTime.now().isBefore(lockoutUntil)) {
        final remaining = lockoutUntil.difference(DateTime.now()).inMinutes + 1;
        throw Exception(
          "Terlalu banyak percobaan. Coba lagi dalam $remaining menit.",
        );
      } else {
        await db.update(
          "user_devices",
          {"failed_attempts": 0, "last_failed_at": null},
          where: "user_id = ? AND keystore_alias = ?",
          whereArgs: [userId, alias],
        );
      }
    }

    final storedHash = device["recovery_code_hash"] as String;
    final valid = await _verifyDeviceRecoveryCode(normalizedCode, storedHash);

    if (!valid) {
      await db.update(
        "user_devices",
        {
          "failed_attempts": attempts + 1,
          "last_failed_at": DateTime.now().toIso8601String(),
        },
        where: "user_id = ? AND keystore_alias = ?",
        whereArgs: [userId, alias],
      );
    } else {
      await db.update(
        "user_devices",
        {"failed_attempts": 0, "last_failed_at": null},
        where: "user_id = ? AND keystore_alias = ?",
        whereArgs: [userId, alias],
      );
    }

    return valid;
  }

  /// Rotasi recovery code perangkat (kode lama hangus).
  Future<String> rotateDeviceRecoveryCode({
    required int userId,
    required String alias,
  }) async {
    final db = await DatabaseHelper.instance.database;

    final row = await db.query(
      "user_devices",
      where: "user_id = ? AND keystore_alias = ?",
      whereArgs: [userId, alias],
    );
    if (row.isEmpty) throw Exception("Perangkat tidak terdaftar.");

    final newCode = _generateRecoveryCode();
    final newCodeHash = await _hashRecoveryCodeCost10(newCode);
    await db.update(
      "user_devices",
      {"recovery_code_hash": newCodeHash},
      where: "user_id = ? AND keystore_alias = ?",
      whereArgs: [userId, alias],
    );
    return newCode;
  }

  /// Apakah akun user sudah punya recovery code (hash tersimpan)?
  /// Aman dipanggil tanpa menampilkan kode plaintext.
  Future<bool> hasRecoveryCode(int userId) async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query(
      "users",
      columns: ["recovery_code"],
      where: "id = ?",
      whereArgs: [userId],
    );
    if (rows.isEmpty) return false;
    final stored = rows.first["recovery_code"];
    return stored != null && stored.toString().isNotEmpty;
  }

  /// Putar recovery code untuk user yang sedang login (secure, per-akun).
  ///
  /// Alur:
  /// 1. Verifikasi password saat ini (bcrypt atau legacy SHA-256).
  /// 2. Generate recovery code baru dengan Random.secure().
  /// 3. Simpan HASH-nya (bcrypt cost 4) ke DB, invalidasi kode lama.
  /// 4. Kembalikan kode ASLI (plaintext) untuk ditampilkan sekali di UI.
  Future<String> rotateRecoveryCode({
    required int userId,
    required String password,
  }) async {
    final db = await DatabaseHelper.instance.database;

    final row = await db.query("users", where: "id = ?", whereArgs: [userId]);
    if (row.isEmpty) throw Exception("User tidak ditemukan.");

    final storedHash = row.first["password_hash"] as String;
    if (!await _verifyPassword(password, storedHash)) {
      throw Exception("Password saat ini salah. Coba lagi.");
    }

    final newCode = _generateRecoveryCode();
    final newCodeHash = await _hashRecoveryCode(newCode);
    await db.update(
      "users",
      {"recovery_code": newCodeHash},
      where: "id = ?",
      whereArgs: [userId],
    );
    return newCode;
  }

  /// Ganti password untuk user yang sedang login (secure, per-akun).
  ///
  /// Alur:
  /// 1. Verifikasi password lama (bcrypt atau legacy SHA-256).
  /// 2. Hash password baru dengan bcrypt (cost 10).
  /// 3. Update hanya password_hash; tidak menyentuh email, role, recovery code,
  ///    atau data akun lain.
  Future<void> changePassword({
    required int userId,
    required String currentPassword,
    required String newPassword,
  }) async {
    if (newPassword.length < 6) {
      throw Exception("Password baru minimal 6 karakter.");
    }

    final db = await DatabaseHelper.instance.database;

    final row = await db.query("users", where: "id = ?", whereArgs: [userId]);
    if (row.isEmpty) throw Exception("User tidak ditemukan.");

    final storedHash = row.first["password_hash"] as String;
    if (!await _verifyPassword(currentPassword, storedHash)) {
      throw Exception("Password saat ini salah. Coba lagi.");
    }

    final newHash = await _hashPasswordBcrypt(newPassword);
    await db.update(
      "users",
      {"password_hash": newHash},
      where: "id = ?",
      whereArgs: [userId],
    );
  }

  Future<void> saveSession(UserModel user) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt("session_user_id", user.id!);
    await prefs.setString("session_user_email", user.email);
    await prefs.setString("session_user_roles", user.roles.join(','));
  }

  Future<UserModel?> getCurrentUser() async {
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getInt("session_user_id");
    if (userId == null) return null;

    final db = await DatabaseHelper.instance.database;
    final results = await db.query(
      "users",
      where: "id = ?",
      whereArgs: [userId],
    );

    if (results.isEmpty) return null;
    return UserModel.fromMap(results.first);
  }

  Future<void> logout() async {
    // ModeService adalah sumber kebenaran tunggal untuk session.
    // Delegasikan agar daftar key tidak berpotensi menyimpang.
    await ModeService.instance.clearSession();
  }

  // Helper to seed default owner if not exists
  // HANYA untuk development/testing (kDebugMode). Pada build release, akun
  // demo tidak dibuat sama sekali agar kredensial demo tidak tersimpan
  // dan dapat menimbulkan risiko keamanan pada distribusi APK.
  Future<void> seedDefaultOwnerAndUser() async {
    if (!kDebugMode) return;

    final db = await DatabaseHelper.instance.database;

    // Cek & insert idempoten berdasarkan LOWER(email) agar seed tidak pernah
    // menabrak UNIQUE constraint walau email lama disimpan dengan kapital.
    Future<void> seedIfMissing(
      String email,
      String fullName,
      String password,
      String role,
    ) async {
      final existing = await db.query(
        "users",
        where: "LOWER(email) = ?",
        whereArgs: [email.toLowerCase()],
      );
      if (existing.isNotEmpty) return;
      final now = DateTime.now().toIso8601String();
      final pwdHash = await _hashPasswordBcrypt(password);
      final recHash = await _hashRecoveryCode(_generateRecoveryCode());
      // Hanya HASH recovery code yang disimpan; plaintext tidak pernah ke DB.
      await db.insert("users", {
        "full_name": fullName,
        "email": email,
        "password_hash": pwdHash,
        "recovery_code": recHash,
        "roles": role,
        "created_at": now,
      });
    }

    await seedIfMissing(
      "owner@motocare.com",
      "Workshop Owner",
      "owner123",
      "owner",
    );
    await seedIfMissing("user@motocare.com", "John Doe", "user123", "user");
  }
}
