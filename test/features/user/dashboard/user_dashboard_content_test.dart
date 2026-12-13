import 'dart:io' as io;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/data/database/database_helper.dart';
import 'package:motocare/data/models/maintenance_record_model.dart';
import 'package:motocare/data/repositories/maintenance_repository.dart';
import 'package:motocare/features/user/dashboard/user_dashboard_screen.dart';
import 'package:motocare/features/owner/dashboard/owner_dashboard_screen.dart';

/// Repository servis yang selalu melempar exception, untuk menguji jalur
/// error dashboard tanpa memodifikasi database.
class _ThrowingMaintenanceRepository extends MaintenanceRepository {
  @override
  Future<List<MaintenanceRecord>> getAll(int userId) =>
      Future.error('Repository di-parse untuk error test');
}

UserModel _user({int id = 1, List<String> roles = const ['user']}) => UserModel(
  id: id,
  fullName: 'Budi',
  email: 'budi@example.com',
  passwordHash: 'x',
  roles: roles,
  createdAt: DateTime.now().toIso8601String(),
);

/// Membersihkan file database test (menggantikan file dan direktori) dan
/// mengembalikan helper ke nama file default.
Future<void> _resetDb() async {
  await DatabaseHelper.instance.closeDatabase();
  DatabaseHelper.setDatabaseFileNameForTest('motocare.db');
  final path = await DatabaseHelper.instance.databasePath;
  final file = io.File(path);
  if (await file.exists()) {
    await file.delete();
  }
  final dir = io.Directory(path);
  if (await dir.exists()) {
    await dir.delete(recursive: true);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    sqfliteFfiInit();
    // Factory "NoIsolate": query SQLite resolve di isolate yang sama sehingga
    // future selesai pada microtask. Tanpa ini, I/O SQLite async di dalam
    // fake-async zone testWidgets tidak pernah resolve ->
    // CircularProgressIndicator berputar selamanya -> test hang.
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await _resetDb();
    // Buka DB sekali agar skema v12 terbentuk dan native asset ter-load.
    await DatabaseHelper.instance.database;
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.closeDatabase();
  });

  testWidgets(
    '1 & 5. User ID valid dengan data servis tersimpan (query kendaraan/servis sukses)',
    (WidgetTester tester) async {
      final db = await DatabaseHelper.instance.database;
      final uid = await db.insert('users', {
        'full_name': 'Budi',
        'email': 'budi@example.com',
        'password_hash': 'x',
        'created_at': DateTime.now().toIso8601String(),
      });
      await db.insert('maintenance_records', {
        'user_id': uid,
        'service_type': 'Ganti Oli',
        'title': 'Servis Rutin',
        'service_date': DateTime.now().toIso8601String(),
        'odometer': 10000,
        'cost': 75000,
        'notes': 'Oli bagus',
        'created_at': DateTime.now().toIso8601String(),
      });

      await tester.pumpWidget(
        MaterialApp(
          home: UserDashboardScreen(user: _user(id: uid)),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Ringkasan Perawatan'), findsOneWidget);
      expect(find.text('Ganti Oli'), findsOneWidget);
      expect(find.text('Rp75.000'), findsNWidgets(3));
      expect(find.text('Tambah Pengingat'), findsOneWidget);
      expect(find.text('Tambah Servis'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('2. User ID valid tanpa data (empty state asli tampil)', (
    WidgetTester tester,
  ) async {
    final db = await DatabaseHelper.instance.database;
    final uid = await db.insert('users', {
      'full_name': 'Budi',
      'email': 'budi@example.com',
      'password_hash': 'x',
      'created_at': DateTime.now().toIso8601String(),
    });

    await tester.pumpWidget(
      MaterialApp(
        home: UserDashboardScreen(user: _user(id: uid)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));

    expect(
      find.text('Belum ada catatan perawatan. Tambahkan catatan pertama Anda!'),
      findsOneWidget,
    );
    expect(find.text('Gagal memuat data dashboard'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    '3. Repository exception ditangkap & tampilkan kartu error (bukan empty state palsu)',
    (WidgetTester tester) async {
      // Biarkan repository melempar exception (bukan path file), agar jalur
      // error dashboard diuji tanpa mengubah isi database.
      final throwingMaintenance = _ThrowingMaintenanceRepository();

      await tester.pumpWidget(
        MaterialApp(
          home: UserDashboardScreen(
            user: _user(id: 999),
            maintenanceRepository: throwingMaintenance,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.text('Gagal memuat data dashboard'), findsOneWidget);
      expect(find.text('Coba Lagi'), findsWidgets);
      expect(
        find.text(
          'Belum ada catatan perawatan. Tambahkan catatan pertama Anda!',
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '4. Body terisi & tidak putih kosong: setelah loading selesai, konten '
    'summary/reminder/history benar-benar ada di tree widget (bukan sekadar '
    'tidak ada exception)',
    (WidgetTester tester) async {
      final db = await DatabaseHelper.instance.database;
      final uid = await db.insert('users', {
        'full_name': 'Budi',
        'email': 'budi@example.com',
        'password_hash': 'x',
        'created_at': DateTime.now().toIso8601String(),
      });
      // Servis dengan odometer > 0 (data kendaraan/odometer tersedia).
      await db.insert('maintenance_records', {
        'user_id': uid,
        'service_type': 'Ganti Oli',
        'title': 'Oil Change',
        'service_date': DateTime.now().toIso8601String(),
        'odometer': 25000,
        'cost': 120000,
        'created_at': DateTime.now().toIso8601String(),
      });

      await tester.pumpWidget(
        MaterialApp(
          home: UserDashboardScreen(user: _user(id: uid)),
        ),
      );
      // Setelah data selesai dimuat (kartu Kendaraan Saya & Lapor Kerusakan
      // masih bisa berputar bila Supabase client offline; tunggu settle).
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(find.text('Ringkasan Perawatan'), findsOneWidget);
      expect(find.text('Tambah Pengingat'), findsOneWidget);
      expect(find.text('Riwayat Perawatan Terbaru'), findsOneWidget);
      expect(find.text('Ganti Oli'), findsOneWidget);
      expect(find.text('Rp120.000'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('5. Panel diagnostik UI TIDAK ada di body (sudah dihapus)', (
    WidgetTester tester,
  ) async {
    final db = await DatabaseHelper.instance.database;
    final uid = await db.insert('users', {
      'full_name': 'Budi',
      'email': 'budi@example.com',
      'password_hash': 'x',
      'created_at': DateTime.now().toIso8601String(),
    });
    await db.insert('maintenance_records', {
      'user_id': uid,
      'service_type': 'Ganti Oli',
      'title': 'Oil Change',
      'service_date': DateTime.now().toIso8601String(),
      'odometer': 25000,
      'cost': 120000,
      'created_at': DateTime.now().toIso8601String(),
    });

    await tester.pumpWidget(
      MaterialApp(
        home: UserDashboardScreen(user: _user(id: uid)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));

    // Panel diagnostik tidak boleh muncul di UI.
    expect(find.textContaining('[DIAG]'), findsNothing);
    // Tidak ada exception di level widget.
    expect(tester.takeException(), isNull);
  });

  testWidgets('6. Owner dashboard tetap berfungsi dan menampilkan konten', (
    WidgetTester tester,
  ) async {
    final db = await DatabaseHelper.instance.database;
    final uid = await db.insert('users', {
      'full_name': 'Budi',
      'email': 'budi@example.com',
      'password_hash': 'x',
      'roles': 'owner',
      'created_at': DateTime.now().toIso8601String(),
    });

    await tester.pumpWidget(
      MaterialApp(
        home: OwnerDashboardScreen(
          owner: _user(id: uid, roles: ['owner']),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Bengkel: Budi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('7. UserModel ID 3, loading=false, error=false, records=0, reminders=0, no odometer '
      '-> Assert all 9 components present.', (WidgetTester tester) async {
    final db = await DatabaseHelper.instance.database;
    final uid = await db.insert('users', {
      'full_name': 'User Tiga',
      'email': 'user3@example.com',
      'password_hash': 'x',
      'created_at': DateTime.now().toIso8601String(),
    });

    await tester.pumpWidget(
      MaterialApp(
        home: UserDashboardScreen(user: _user(id: uid)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));

    // 1. Ringkasan Perawatan (card)
    expect(find.text('Ringkasan Perawatan'), findsOneWidget);
    // 2. Total Catatan: 0
    expect(find.text('Total Catatan'), findsOneWidget);
    // 3. Total Biaya: Rp0
    expect(find.text('Rp0'), findsWidgets);
    // 4. Odometer Terakhir: Belum ada
    expect(find.text('Belum ada'), findsWidgets);
    // 5. "Belum ada pengingat"
    expect(find.text('Belum ada pengingat'), findsOneWidget);
    // 6. Tambah Pengingat (button)
    expect(find.text('Tambah Pengingat'), findsOneWidget);
    // 7. Riwayat Perawatan Terbaru
    expect(find.text('Riwayat Perawatan Terbaru'), findsOneWidget);
    // 8. "Belum ada catatan perawatan"
    expect(
      find.text('Belum ada catatan perawatan. Tambahkan catatan pertama Anda!'),
      findsOneWidget,
    );
    // 9. Tambah Servis (FAB)
    expect(find.text('Tambah Servis'), findsOneWidget);

    expect(tester.takeException(), isNull);
  });

  testWidgets(
    '8. Kartu Riwayat di dashboard: klik -> buka Detail Servis (read-only) -> '
    'Hapus dengan konfirmasi -> hapus 1 record dari DB -> dashboard ter-update',
    (WidgetTester tester) async {
      final db = await DatabaseHelper.instance.database;
      final uid = await db.insert('users', {
        'full_name': 'Budi',
        'email': 'budi@example.com',
        'password_hash': 'x',
        'created_at': DateTime.now().toIso8601String(),
      });
      final rid = await db.insert('maintenance_records', {
        'user_id': uid,
        'service_type': 'Ganti Oli',
        'title': 'Oil Change',
        'service_date': DateTime.now().toIso8601String(),
        'odometer': 25000,
        'cost': 120000,
        'notes': 'Oli bagus',
        'created_at': DateTime.now().toIso8601String(),
      });

      await tester.pumpWidget(
        MaterialApp(
          home: UserDashboardScreen(user: _user(id: uid)),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));

      // Record tampil di dashboard
      expect(find.text('Ganti Oli'), findsOneWidget);
      expect(find.text('Total Catatan'), findsOneWidget);

      // Tidak ada ikon delete di kartu dashboard
      expect(find.byIcon(Icons.delete_outline), findsNothing);

      // Klik kartu -> buka halaman Detail Servis (read-only).
      // Kartu riwayat bisa berada di luar viewport test (600px) setelah
      // penambahan kartu pencarian OSM di atasnya; pastikan terlihat.
      await tester.ensureVisible(find.text('Ganti Oli').first);
      await tester.tap(find.text('Ganti Oli').first);
      await tester.pumpAndSettle();
      expect(find.text('Detail Servis'), findsOneWidget);
      expect(find.text('Ganti Oli'), findsOneWidget);
      expect(find.text('Rp120.000'), findsOneWidget);
      expect(find.text('Oli bagus'), findsOneWidget);

      // Detail -> tombol Hapus
      await tester.tap(find.widgetWithText(OutlinedButton, 'Hapus Catatan'));
      await tester.pumpAndSettle();
      expect(
        find.text('Hapus Catatan'),
        findsWidgets,
      ); // dialog title + content maybe

      // Batal -> record tetap ada, kembali ke detail
      await tester.tap(find.text('Batal').first);
      await tester.pumpAndSettle();
      expect(find.text('Detail Servis'), findsOneWidget);
      expect(find.text('Ganti Oli'), findsOneWidget);

      // Hapus -> konfirmasi Hapus
      await tester.tap(find.widgetWithText(OutlinedButton, 'Hapus Catatan'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Hapus'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      // Kembali ke dashboard, record terhapus dari DB
      final remaining = await db.query(
        'maintenance_records',
        where: 'id = ?',
        whereArgs: [rid],
      );
      expect(remaining, isEmpty);

      // Dashboard ter-update: empty state muncul
      expect(
        find.text(
          'Belum ada catatan perawatan. Tambahkan catatan pertama Anda!',
        ),
        findsOneWidget,
      );
      expect(find.text('Ganti Oli'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
