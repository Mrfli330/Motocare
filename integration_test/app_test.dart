import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:motocare/main.dart';
import 'package:flutter/material.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:motocare/services/auth_service.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // Test berjalan di host (Windows) yang tidak memiliki plugin sqflite
  // native, jadi factory SQLite harus diinisialisasi manual.
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  testWidgets('Integration Test: Login, mode switch, logout', (
    WidgetTester tester,
  ) async {
    // Buat akun test sementara — tidak bergantung pada demo credentials yang
    // hanya di-seed pada kDebugMode (tidak tersedia di build release).
    const testEmail = 'integration_test@example.com';
    try {
      await AuthService().registerUser(
        fullName: 'Test User',
        email: testEmail,
        password: 'password123',
      );
    } catch (_) {
      // Sudah ada dari run sebelumnya — abaikan.
    }

    await tester.pumpWidget(const MotoCareApp());
    await tester.pumpAndSettle(const Duration(seconds: 3));

    // Jika ada sesi tersisa, aplikasi mungkin auto-navigate. Tangani kedua kasus.
    if (find.text('Login').evaluate().isNotEmpty) {
      await tester.enterText(find.byType(TextFormField).at(0), testEmail);
      await tester.enterText(find.byType(TextFormField).at(1), 'password123');
      await tester.tap(find.text('Login'));
      await tester.pumpAndSettle(const Duration(seconds: 3));
    }

    // Either RoleSelection or a dashboard is expected now.
    final onRoleSelection = find
        .textContaining('Pilih mode aplikasi')
        .evaluate()
        .isNotEmpty;
    final onDashboard =
        find.textContaining('Halo').evaluate().isNotEmpty ||
        find.textContaining('Ringkasan Bengkel').evaluate().isNotEmpty;
    expect(
      onRoleSelection || onDashboard,
      isTrue,
      reason: 'Expected role selection or dashboard after login',
    );

    // If on role selection, pick User mode.
    if (onRoleSelection) {
      await tester.tap(find.text('Mode User'));
      await tester.pumpAndSettle(const Duration(seconds: 2));
    }
    expect(
      find.textContaining('Halo').evaluate().isNotEmpty,
      isTrue,
      reason: 'Expected User dashboard',
    );

    // Logout -> dialog
    await tester.tap(find.byIcon(Icons.logout));
    await tester.pumpAndSettle();
    expect(
      find.text('Pilihan').evaluate().isNotEmpty,
      isTrue,
      reason: 'Expected mode dialog on logout',
    );

    // Switch to Owner mode
    await tester.tap(find.text('Pindah ke Owner'));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(
      find.textContaining('Ringkasan Bengkel').evaluate().isNotEmpty,
      isTrue,
      reason: 'Expected Owner dashboard after mode switch',
    );

    // Exit to login
    await tester.tap(find.byIcon(Icons.logout));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Logout Akun'));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(
      find.text('Login').evaluate().isNotEmpty,
      isTrue,
      reason: 'Expected login screen after exit',
    );
  });
}
