import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/services/auth_service.dart';
import 'package:motocare/data/database/database_helper.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:crypto/crypto.dart';

import 'dart:convert';

/// Test autentikasi lokal SQLite (AuthService).
/// Memakai database test (sqflite_common_ffi); data dihapus tiap test,
/// tidak menyentuh data pengguna nyata di perangkat.
void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    // Database khusus file test ini agar tidak bentrok dengan file test lain
    // (flutter test default menjalankan beberapa file test secara paralel).
    await DatabaseHelper.instance.close();
    DatabaseHelper.setDatabaseFileNameForTest('motocare_auth_test.db');
    final db = await DatabaseHelper.instance.database;
    await db.delete('users');
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.close();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    // Bersihkan data tabel users agar test registrasi & login konsisten.
    final db = await DatabaseHelper.instance.database;
    await db.delete('users');
  });

  group('Register & Normalisasi Email:', () {
    test(
      'Registrasi email baru valid (format wajar) dan disimpan lowercase',
      () async {
        final auth = AuthService();
        final user = await auth.registerUser(
          fullName: 'Rafli Test',
          email: '  Rafli123@Example.com  ',
          password: 'rahasia123',
        );
        expect(user, isNotNull);
        expect(user!.email, 'rafli123@example.com');
        // Verifikasi hash baru menggunakan format bcrypt.
        expect(user.passwordHash, startsWith(r'$2'));
      },
    );

    test('Registrasi email duplikat ditolak dengan pesan jelas', () async {
      final auth = AuthService();
      await auth.registerUser(
        fullName: 'User Satu',
        email: 'duplikat@example.com',
        password: 'password123',
      );
      expect(
        () async => await auth.registerUser(
          fullName: 'User Dua',
          email: 'DUPLIKAT@Example.com',
          password: 'password123',
        ),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'pesan',
            contains('sudah terdaftar'),
          ),
        ),
      );
    });

    test('Registrasi dengan format email tidak wajar ditolak', () async {
      final auth = AuthService();
      expect(
        () async => await auth.registerUser(
          fullName: 'Bukan Email',
          email: 'bukan-email-valid',
          password: 'password123',
        ),
        throwsA(isA<Exception>()),
      );
    });
  });

  tearDown(() async {
    // Lepas handle DB tiap test agar tidak terjadi SQLITE_LOCKED ketika
    // test file lain berjalan bersamaan pada file database yang sama.
    await DatabaseHelper.instance.close();
  });

  group('Login:', () {
    test(
      'Login berulang dengan email dan password yang sama berhasil',
      () async {
        final auth = AuthService();
        await auth.registerUser(
          fullName: 'Login User',
          email: 'login@example.com',
          password: 'pass123',
        );

        final first = await auth.login('login@example.com', 'pass123');
        expect(first, isNotNull);

        final second = await auth.login('LOGIN@example.com', 'pass123');
        expect(second, isNotNull);
      },
    );

    test('Login dengan password salah ditolak', () async {
      final auth = AuthService();
      await auth.registerUser(
        fullName: 'Pass User',
        email: 'pass@example.com',
        password: 'benar123',
      );
      final user = await auth.login('pass@example.com', 'salah123');
      expect(user, isNull);
    });

    test('Login email yang belum terdaftar ditolak', () async {
      final auth = AuthService();
      final user = await auth.login('tidakada@example.com', 'pass123');
      expect(user, isNull);
    });

    test('Login akun demo seed (kDebugMode) valid', () async {
      final auth = AuthService();
      // Seed akun demo owner & user
      await auth.seedDefaultOwnerAndUser();
      final owner = await auth.login('owner@motocare.com', 'owner123');
      expect(owner, isNotNull);
      expect(owner!.roles.contains('owner'), isTrue);
      final user = await auth.login('user@motocare.com', 'user123');
      expect(user, isNotNull);
      expect(user!.roles.contains('user'), isTrue);
    });
  });

  group('Migrasi Legacy SHA-256 ke Bcrypt:', () {
    /// Helper: buat akun dengan hash SHA-256 legacy (tanpa salt) —
    /// mensimulasikan data lama sebelum migrasi.
    Future<void> insertLegacyAccount({
      required String email,
      required String password,
    }) async {
      final db = await DatabaseHelper.instance.database;
      final sha256Hash = sha256.convert(utf8.encode(password)).toString();
      await db.insert('users', {
        'full_name': 'Lama',
        'email': email,
        'password_hash': sha256Hash,
        'password_salt': null,
        'roles': 'user',
        'created_at': DateTime.now().toIso8601String(),
      });
    }

    test(
      'Login akun lama (SHA-256) berhasil, lalu hash di-upgrade ke bcrypt',
      () async {
        await insertLegacyAccount(
          email: 'lama@example.com',
          password: 'lama123',
        );
        final auth = AuthService();
        final user = await auth.login('lama@example.com', 'lama123');
        expect(user, isNotNull);

        // Verifikasi hash di DB sudah di-upgrade ke bcrypt.
        final db = await DatabaseHelper.instance.database;
        final rows = await db.query(
          'users',
          where: 'email = ?',
          whereArgs: ['lama@example.com'],
        );
        expect(rows.first['password_hash'], startsWith(r'$2'));

        // Login kedua kali (hash sudah bcrypt) tetap berhasil.
        final user2 = await auth.login('lama@example.com', 'lama123');
        expect(user2, isNotNull);
      },
    );

    test(
      'Login akun lama dengan password salah TIDAK memicu upgrade',
      () async {
        await insertLegacyAccount(
          email: 'salah@example.com',
          password: 'benar',
        );
        final auth = AuthService();
        final result = await auth.login('salah@example.com', 'salah');
        expect(result, isNull);

        // Hash di DB tetap SHA-256 (tidak di-upgrade karena password salah).
        final db = await DatabaseHelper.instance.database;
        final rows = await db.query(
          'users',
          where: 'email = ?',
          whereArgs: ['salah@example.com'],
        );
        expect(rows.first['password_hash'], isNot(startsWith(r'$2')));
      },
    );

    test(
      'Akun baru registrasi langsung pakai bcrypt, tidak butuh migrasi',
      () async {
        final auth = AuthService();
        await auth.registerUser(
          fullName: 'Baru',
          email: 'baru@example.com',
          password: 'baru123',
        );
        final db = await DatabaseHelper.instance.database;
        final rows = await db.query(
          'users',
          where: 'email = ?',
          whereArgs: ['baru@example.com'],
        );
        expect(rows.first['password_hash'], startsWith(r'$2'));

        final user = await auth.login('baru@example.com', 'baru123');
        expect(user, isNotNull);
      },
    );
  });
}
