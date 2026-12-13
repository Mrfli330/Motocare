import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/services/auth_service.dart';
import 'package:motocare/data/database/database_helper.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:crypto/crypto.dart';
import 'package:bcrypt/bcrypt.dart';

import 'dart:convert';

/// Regression test untuk fitur:
/// 1. Lupa Password (recovery code + reset password bcrypt)
/// 2. Notifikasi akun belum terdaftar saat login (loginWithResult)
///
/// Memakai database test terpisah (sqflite_common_ffi); tidak menyentuh
/// data pengguna nyata.
void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await DatabaseHelper.instance.close();
    DatabaseHelper.setDatabaseFileNameForTest('motocare_auth_recovery_test.db');
    final db = await DatabaseHelper.instance.database;
    await db.delete('users');
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.close();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final db = await DatabaseHelper.instance.database;
    await db.delete('users');
  });

  tearDown(() async {
    await DatabaseHelper.instance.close();
  });

  /// Helper: baca row user dengan field recovery_code (hash) dari DB.
  Future<Map<String, dynamic>> fetchUserRow(String email) async {
    final db = await DatabaseHelper.instance.database;
    return (await db.query(
      'users',
      where: 'LOWER(email) = ?',
      whereArgs: [email.toLowerCase()],
    )).first;
  }

  /// Helper: buat akun legacy SHA-256 tanpa recovery_code (mensimulasikan
  /// akun lama hasil migrasi sebelum fitur recovery code ada).
  Future<void> insertLegacyAccount({
    required String email,
    required String password,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final sha256Hash = sha256.convert(utf8.encode(password)).toString();
    await db.insert('users', {
      'full_name': 'Akun Lama',
      'email': email,
      'password_hash': sha256Hash,
      'password_salt': null,
      'recovery_code': null,
      'roles': 'user',
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  group('Recovery Code saat Registrasi:', () {
    test('Registrasi menghasilkan recovery code unik 8 karakter', () async {
      final auth = AuthService();
      final user = await auth.registerUser(
        fullName: 'User Recovery',
        email: 'recovery@example.com',
        password: 'rahasia123',
      );
      expect(user, isNotNull);
      expect(user!.recoveryCode, isNotNull);
      expect(user.recoveryCode!.length, 8);
      expect(
        RegExp(r'^[A-Z2-9]{8}$').hasMatch(user.recoveryCode!),
        isTrue,
        reason: 'Recovery code harus huruf besar/angka tanpa karakter ambigu',
      );

      // Recovery code tersimpan di database sebagai HASH bcrypt, bukan plaintext.
      final row = await fetchUserRow('recovery@example.com');
      final stored = row['recovery_code'] as String;
      expect(
        stored,
        startsWith(r'$2'),
        reason: 'DB harus menyimpan hash bcrypt, bukan plaintext',
      );
      expect(
        stored,
        isNot(equals(user.recoveryCode)),
        reason: 'Hash tidak boleh sama persis dengan plaintext',
      );
      expect(
        BCrypt.checkpw(user.recoveryCode!, stored),
        isTrue,
        reason: 'Hash harus dapat diverifikasi terhadap plaintext',
      );
    });

    test('Dua registrasi berbeda menghasilkan recovery code berbeda', () async {
      final auth = AuthService();
      final u1 = await auth.registerUser(
        fullName: 'User Satu',
        email: 'satu@example.com',
        password: 'pass1234',
      );
      final u2 = await auth.registerUser(
        fullName: 'User Dua',
        email: 'dua@example.com',
        password: 'pass1234',
      );
      expect(u1!.recoveryCode, isNot(u2!.recoveryCode));
    });
  });

  group('Login membedakan email belum terdaftar vs password salah:', () {
    test(
      'Email belum terdaftar -> emailNotRegistered dengan pesan khusus',
      () async {
        final auth = AuthService();
        final result = await auth.loginWithResult(
          'belumada@example.com',
          'apapun123',
        );
        expect(result.status, LoginResultStatus.emailNotRegistered);
        expect(result.user, isNull);
        expect(
          result.message,
          'Anda belum memiliki akun MotoCare. Silakan registrasi terlebih dahulu.',
        );
      },
    );

    test('Email terdaftar tapi password salah -> wrongPassword', () async {
      final auth = AuthService();
      await auth.registerUser(
        fullName: 'User Login',
        email: 'ada@example.com',
        password: 'benar123',
      );
      final result = await auth.loginWithResult('ada@example.com', 'salah123');
      expect(result.status, LoginResultStatus.wrongPassword);
      expect(result.user, isNull);
      expect(result.message, isNotNull);
      expect(result.message, isNot(contains('belum memiliki akun')));
    });

    test('Email & password benar -> success dengan user', () async {
      final auth = AuthService();
      await auth.registerUser(
        fullName: 'User OK',
        email: 'ok@example.com',
        password: 'benar123',
      );
      final result = await auth.loginWithResult('ok@example.com', 'benar123');
      expect(result.status, LoginResultStatus.success);
      expect(result.user, isNotNull);
      expect(result.user!.email, 'ok@example.com');
    });

    test(
      'API lama login() tetap kompatibel (null saat gagal, user saat sukses)',
      () async {
        final auth = AuthService();
        await auth.registerUser(
          fullName: 'User Lama',
          email: 'kompat@example.com',
          password: 'benar123',
        );
        expect(await auth.login('kompat@example.com', 'salah'), isNull);
        expect(await auth.login('tidakada@example.com', 'x'), isNull);
        expect(await auth.login('kompat@example.com', 'benar123'), isNotNull);
      },
    );
  });

  group('Verifikasi Recovery Code:', () {
    test('Recovery code benar -> true', () async {
      final auth = AuthService();
      final user = await auth.registerUser(
        fullName: 'Verif',
        email: 'verif@example.com',
        password: 'pass1234',
      );
      final ok = await auth.verifyRecoveryCode(
        email: 'verif@example.com',
        recoveryCode: user!.recoveryCode!,
      );
      expect(ok, isTrue);
    });

    test('Recovery code salah -> false', () async {
      final auth = AuthService();
      await auth.registerUser(
        fullName: 'Verif',
        email: 'verif2@example.com',
        password: 'pass1234',
      );
      final ok = await auth.verifyRecoveryCode(
        email: 'verif2@example.com',
        recoveryCode: 'ZZZZ9999',
      );
      expect(ok, isFalse);
    });

    test('Email tidak terdaftar -> false (bukan bukti kepemilikan)', () async {
      final auth = AuthService();
      final ok = await auth.verifyRecoveryCode(
        email: 'hantu@example.com',
        recoveryCode: 'APAAPUN1',
      );
      expect(ok, isFalse);
    });

    test('Kode kosong -> false', () async {
      final auth = AuthService();
      await auth.registerUser(
        fullName: 'Verif',
        email: 'verif3@example.com',
        password: 'pass1234',
      );
      expect(
        await auth.verifyRecoveryCode(
          email: 'verif3@example.com',
          recoveryCode: '   ',
        ),
        isFalse,
      );
    });

    test('Normalisasi: huruf kecil + dash tetap diterima', () async {
      final auth = AuthService();
      final user = await auth.registerUser(
        fullName: 'Verif',
        email: 'verif4@example.com',
        password: 'pass1234',
      );
      final code = user!.recoveryCode!;
      final lowerWithDash =
          '${code.substring(0, 4).toLowerCase()}-'
          '${code.substring(4).toLowerCase()}';
      final ok = await auth.verifyRecoveryCode(
        email: 'VERIF4@example.com',
        recoveryCode: lowerWithDash,
      );
      expect(ok, isTrue);
    });
  });

  group('Reset Password dengan Recovery Code:', () {
    test('Reset sukses: password baru (bcrypt) bisa login, password lama ditolak, recovery code dirotasi', () async {
      final auth = AuthService();
      final user = await auth.registerUser(
        fullName: 'Reset',
        email: 'reset@example.com',
        password: 'lama123',
      );
      final oldCode = user!.recoveryCode!;

      final newCode = await auth.resetPassword(
        email: 'reset@example.com',
        recoveryCode: oldCode,
        newPassword: 'baru456',
      );

      // Recovery code baru dikembalikan (plaintext) & berbeda dari lama.
      expect(newCode, isNotNull);
      expect(newCode.length, 8);
      expect(
        newCode,
        isNot(equals(oldCode)),
        reason: 'Setelah reset, recovery code harus dirotasi',
      );

      // Hash baru di DB adalah bcrypt (hash kode baru).
      final row = await fetchUserRow('reset@example.com');
      final storedCodeHash = row['recovery_code'] as String;
      expect(storedCodeHash, startsWith(r'$2'));
      expect(
        storedCodeHash,
        isNot(equals(oldCode)),
        reason: 'Hash kode lama harus diganti hash kode baru',
      );
      expect(
        BCrypt.checkpw(newCode, storedCodeHash),
        isTrue,
        reason: 'Hash baru harus cocok dengan recovery code baru',
      );
      expect(
        BCrypt.checkpw(oldCode, storedCodeHash),
        isFalse,
        reason: 'Hash kode lama tidak boleh cocok lagi (sudah diinvalidasi)',
      );

      // Hash password baru harus bcrypt.
      expect(row['password_hash'], startsWith(r'$2'));

      // Login dengan password baru berhasil.
      final loginBaru = await auth.loginWithResult(
        'reset@example.com',
        'baru456',
      );
      expect(loginBaru.status, LoginResultStatus.success);

      // Login dengan password lama ditolak sebagai wrongPassword.
      final loginLama = await auth.loginWithResult(
        'reset@example.com',
        'lama123',
      );
      expect(loginLama.status, LoginResultStatus.wrongPassword);
    });

    test('Setelah reset: recovery code LAMA tidak bisa dipakai lagi, kode BARU bisa', () async {
      final auth = AuthService();
      final user = await auth.registerUser(
        fullName: 'Rotasi',
        email: 'rotasi@example.com',
        password: 'lama123',
      );
      final oldCode = user!.recoveryCode!;
      final newCode = await auth.resetPassword(
        email: 'rotasi@example.com',
        recoveryCode: oldCode,
        newPassword: 'baru456',
      );

      // Kode lama ditolak untuk reset berikutnya.
      expect(
        await auth.verifyRecoveryCode(
          email: 'rotasi@example.com',
          recoveryCode: oldCode,
        ),
        isFalse,
        reason: 'Recovery code lama harus diinvalidasi setelah dipakai',
      );
      // Kode baru diterima.
      expect(
        await auth.verifyRecoveryCode(
          email: 'rotasi@example.com',
          recoveryCode: newCode,
        ),
        isTrue,
        reason: 'Recovery code baru harus valid',
      );
      // Reset lagi dengan kode baru berhasil.
      final newer = await auth.resetPassword(
        email: 'rotasi@example.com',
        recoveryCode: newCode,
        newPassword: 'terbaru789',
      );
      expect(newer, isNot(equals(newCode)));
      final login = await auth.loginWithResult(
        'rotasi@example.com',
        'terbaru789',
      );
      expect(login.status, LoginResultStatus.success);
    });

    test(
      'Reset dengan recovery code salah -> throw, password tidak berubah',
      () async {
        final auth = AuthService();
        await auth.registerUser(
          fullName: 'Reset',
          email: 'reset2@example.com',
          password: 'lama123',
        );
        expect(
          () async => await auth.resetPassword(
            email: 'reset2@example.com',
            recoveryCode: 'SALAH123',
            newPassword: 'baru456',
          ),
          throwsA(
            isA<Exception>().having(
              (e) => e.toString(),
              'pesan',
              contains('Kode Pemulihan'),
            ),
          ),
        );
        // Password lama masih berlaku.
        final r = await auth.loginWithResult('reset2@example.com', 'lama123');
        expect(r.status, LoginResultStatus.success);
      },
    );

    test('Reset untuk email tidak terdaftar -> throw', () async {
      final auth = AuthService();
      expect(
        () async => await auth.resetPassword(
          email: 'hantu@example.com',
          recoveryCode: 'APAAPUN1',
          newPassword: 'baru456',
        ),
        throwsA(isA<Exception>()),
      );
    });

    test('Password baru terlalu pendek -> throw sebelum cek kode', () async {
      final auth = AuthService();
      final user = await auth.registerUser(
        fullName: 'Reset',
        email: 'reset3@example.com',
        password: 'lama123',
      );
      expect(
        () async => await auth.resetPassword(
          email: 'reset3@example.com',
          recoveryCode: user!.recoveryCode!,
          newPassword: 'abc',
        ),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'pesan',
            contains('minimal 6 karakter'),
          ),
        ),
      );
    });
  });

  group('Kompatibilitas akun lama (legacy SHA-256, tanpa recovery code):', () {
    test('Login akun lama sukses lalu recovery code otomatis dibuat', () async {
      await insertLegacyAccount(
        email: 'legacy@example.com',
        password: 'lama123',
      );
      final auth = AuthService();

      // Sebelum login: recovery_code masih null.
      var db = await DatabaseHelper.instance.database;
      var rows = await db.query(
        'users',
        where: 'email = ?',
        whereArgs: ['legacy@example.com'],
      );
      expect(rows.first['recovery_code'], isNull);

      final result = await auth.loginWithResult(
        'legacy@example.com',
        'lama123',
      );
      expect(result.status, LoginResultStatus.success);
      // Akun lama memperoleh recovery code plaintext untuk ditampilkan di dialog.
      expect(result.newRecoveryCode, isNotNull);
      expect(result.newRecoveryCode!.length, 8);
      expect(
        result.user!.recoveryCode,
        isNull,
        reason:
            'UserModel login biasa tidak membawa plaintext (hanya hash di DB)',
      );

      // Setelah login: recovery_code tersimpan sebagai HASH bcrypt (bukan plaintext).
      final row = await fetchUserRow('legacy@example.com');
      final stored = row['recovery_code'] as String;
      expect(stored, startsWith(r'$2'));
      expect(stored, isNot(equals(result.newRecoveryCode)));
      expect(BCrypt.checkpw(result.newRecoveryCode!, stored), isTrue);
      expect(row['password_hash'], startsWith(r'$2'));

      // Recovery code yang baru dibuat bisa dipakai reset password.
      await auth.resetPassword(
        email: 'legacy@example.com',
        recoveryCode: result.newRecoveryCode!,
        newPassword: 'baru789',
      );
      final after = await auth.loginWithResult('legacy@example.com', 'baru789');
      expect(after.status, LoginResultStatus.success);
      expect(
        after.newRecoveryCode,
        isNull,
        reason:
            'Login berikutnya tidak boleh membuat recovery code baru berulang',
      );

      // Dan tetap boleh dipakai untuk reset.
      final again = await auth.loginWithResult('legacy@example.com', 'baru789');
      expect(
        again.newRecoveryCode,
        isNull,
        reason: 'Setelah login, recovery code hash sudah ada -> tidak boleh generate lagi',
      );
    });

    test(
      'Login berulang akun lama TIDAK membuat recovery code baru berulang',
      () async {
        await insertLegacyAccount(
          email: 'legacy3@example.com',
          password: 'lama123',
        );
        final auth = AuthService();

        final first = await auth.loginWithResult(
          'legacy3@example.com',
          'lama123',
        );
        expect(first.status, LoginResultStatus.success);
        expect(first.newRecoveryCode, isNotNull);
        final firstStored =
            (await fetchUserRow('legacy3@example.com'))['recovery_code']
                as String;
        expect(firstStored, startsWith(r'$2'));

        // Login kedua dengan password yang sama: harus TIDAK menghasilkan kode baru.
        final second = await auth.loginWithResult(
          'legacy3@example.com',
          'lama123',
        );
        expect(second.status, LoginResultStatus.success);
        expect(
          second.newRecoveryCode,
          isNull,
          reason: 'Recovery code tidak boleh di-generate ulang setiap login',
        );

        final secondStored =
            (await fetchUserRow('legacy3@example.com'))['recovery_code']
                as String;
        expect(
          secondStored,
          firstStored,
          reason:
              'Hash recovery code harus sama (tidak berubah saat login ulang)',
        );
      },
    );

    test(
      'Akun lama dengan password salah tetap ditolak & tidak ada perubahan',
      () async {
        await insertLegacyAccount(
          email: 'legacy2@example.com',
          password: 'benar',
        );
        final auth = AuthService();
        final result = await auth.loginWithResult(
          'legacy2@example.com',
          'salah',
        );
        expect(result.status, LoginResultStatus.wrongPassword);

        final db = await DatabaseHelper.instance.database;
        final rows = await db.query(
          'users',
          where: 'email = ?',
          whereArgs: ['legacy2@example.com'],
        );
        // Hash tetap SHA-256 (tidak di-upgrade), recovery_code tetap null.
        expect(rows.first['password_hash'], isNot(startsWith(r'$2')));
        expect(rows.first['recovery_code'], isNull);
      },
    );
  });

  group('Seed akun demo juga punya recovery code:', () {
    test('seedDefaultOwnerAndUser menyimpan recovery code', () async {
      final auth = AuthService();
      await auth.seedDefaultOwnerAndUser();
      final db = await DatabaseHelper.instance.database;
      final rows = await db.query('users');
      expect(rows.length, greaterThanOrEqualTo(2));
      for (final row in rows) {
        // Recovery code disimpan sebagai hash bcrypt (bukan plaintext 8-karakter).
        expect(row['recovery_code'], startsWith(r'$2'));
      }
    });
  });

  group('isEmailRegistered:', () {
    test('true untuk email terdaftar, false untuk tidak terdaftar', () async {
      final auth = AuthService();
      await auth.registerUser(
        fullName: 'Cek',
        email: 'cek@example.com',
        password: 'pass1234',
      );
      expect(await auth.isEmailRegistered('CEK@example.com'), isTrue);
      expect(await auth.isEmailRegistered('nope@example.com'), isFalse);
    });
  });
}
