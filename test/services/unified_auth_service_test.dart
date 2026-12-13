import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/services/unified_auth_service.dart';
import 'package:motocare/data/database/database_helper.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Tes keamanan: registrasi publik TIDAK boleh memberi hak Owner.
///
/// Prinsip (ISSUE-03):
/// - `UnifiedAuthService.register` selalu menghasilkan role `['user']`
///   pada hasil (dan SQLite lokal), apa pun input.
/// - Parameter `role` sudah dihapus dari signature — tidak ada jalan untuk
///   mengirim role istimewa dari pemanggil.
void main() {
  group('UnifiedAuthService.register — role keamanan', () {
    setUpAll(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      // Database khusus file test ini agar tidak bentrok dengan file test lain
      // (flutter test default menjalankan beberapa file test secara paralel).
      await DatabaseHelper.instance.close();
      DatabaseHelper.setDatabaseFileNameForTest('motocare_unified_auth_test.db');
    });

    tearDownAll(() async {
      await DatabaseHelper.instance.close();
    });

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final db = await DatabaseHelper.instance.database;
      await db.delete('users');
    });

    // Registrasi online memerlukan Supabase konfigurasi; pada unit test
    // `SupabaseService.instance` tidak ada sehingga isOnlineAvailable=false
    // dan jalur online dilewati (tidak ada akses jaringan produksi).
    //
    // Karena itu tes ini menargetkan jalur lokal/SQLite yang menghasilkan
    // akun dengan role default 'user'.

    test('hasil registrasi selalu role user (bukan owner)', () async {
      final result = await UnifiedAuthService.instance.register(
        fullName: 'User Test',
        email: 'role.user.test@example.com',
        password: 'password123',
      );

      expect(result.success, isTrue);
      expect(result.user, isNotNull);
      expect(result.user!.roles, isNotEmpty);
      expect(result.user!.roles.contains('user'), isTrue);
      // Dilarang: akun publik tidak boleh lahir sebagai owner tunggal.
      expect(
        result.user!.roles.contains('owner') &&
            !result.user!.roles.contains('user'),
        isFalse,
      );
    });
  });
}
