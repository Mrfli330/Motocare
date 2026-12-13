import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/features/auth/screens/forgot_password_screen.dart';
import 'package:motocare/features/auth/screens/login_screen.dart';
import 'package:motocare/features/auth/screens/register_screen.dart';
import 'package:motocare/services/auth_service.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/data/database/database_helper.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await DatabaseHelper.instance.close();
    DatabaseHelper.setDatabaseFileNameForTest('motocare_auth_widget_test.db');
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

  Widget buildTestableWidget(Widget child) {
    return MaterialApp(home: child);
  }

  group('LoginScreen UI & Navigasi Baru:', () {
    testWidgets('Terdapat tombol "Lupa Password?" pada halaman login', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildTestableWidget(const LoginScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Lupa Password?'), findsOneWidget);
    });

    testWidgets('Klik "Lupa Password?" membuka ForgotPasswordScreen', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildTestableWidget(const LoginScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Lupa Password?'));
      await tester.pumpAndSettle();

      expect(find.byType(ForgotPasswordScreen), findsOneWidget);
      expect(find.text('Pemulihan Password'), findsOneWidget);
    });

    testWidgets(
      'Login dengan email belum terdaftar menampilkan notifikasi khusus dan tombol "Daftar Sekarang"',
      (WidgetTester tester) async {
        // Pastikan email uji benar-benar belum terdaftar.
        // Dalam testWidgets (zona FakeAsync), panggilan DB nyata harus dibungkus
        // tester.runAsync — jika tidak, Future tidak pernah selesai (hang).
        final auth = AuthService();
        final pre = await tester.runAsync(() async {
          final registered = await auth.isEmailRegistered('hantu@motocare.com');
          final r = await auth.loginWithResult(
            'hantu@motocare.com',
            'pass1234',
          );
          return MapEntry(registered, r.status);
        });
        expect(pre!.key, isFalse);
        expect(pre.value, LoginResultStatus.emailNotRegistered);

        await tester.pumpWidget(buildTestableWidget(const LoginScreen()));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Email'),
          'hantu@motocare.com',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Password'),
          'pass1234',
        );

        await tester.tap(find.widgetWithText(ElevatedButton, 'Login'));
        // _login() memicu query DB nyata (bukan zone FakeAsync). Beri event loop
        // nyata waktu menyelesaikan query sebelum SnackBar dirender (condition-based,
        // bukan pump duration buat sembunyikan kegagalan).
        final deadline = DateTime.now().add(const Duration(seconds: 15));
        while (find.byType(SnackBar).evaluate().isEmpty &&
            DateTime.now().isBefore(deadline)) {
          await tester.runAsync(
            () async => await Future.delayed(Duration.zero),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }

        expect(
          find.text(
            'Anda belum memiliki akun MotoCare. '
            'Silakan registrasi terlebih dahulu.',
          ),
          findsOneWidget,
        );

        // Tombol "Daftar Sekarang" tersedia
        expect(find.text('Daftar Sekarang'), findsOneWidget);

        // Tidak diarahkan ke dashboard
        expect(find.byType(LoginScreen), findsOneWidget);

        // SnackBar muncul di tree → tunggu animasi entrance selesai (SnackBar
        // slide-in ~250ms + margin) agar tombol "Daftar Sekarang" masuk layar.
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 400));

        // Klik "Daftar Sekarang" → RegisterScreen.
        await tester.tap(find.text('Daftar Sekarang'), warnIfMissed: false);
        // Beri event loop nyata untuk menjalankan Navigator.push (route baru),
        // lalu pump untuk merender halaman baru.
        await tester.runAsync(() async => await Future.delayed(Duration.zero));
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(RegisterScreen), findsOneWidget);
      },
    );

    testWidgets(
      'Login dengan password salah menampilkan pesan beda dari email belum terdaftar',
      (WidgetTester tester) async {
        final auth = AuthService();
        // testWidgets berjalan di zona FakeAsync: panggilan DB nyata harus
        // dibungkus tester.runAsync agar Future benar-benar selesai.
        await tester.runAsync(
          () => auth.registerUser(
            fullName: 'Akun Asli',
            email: 'asli@motocare.com',
            password: 'passwordBenar123',
          ),
        );

        await tester.pumpWidget(buildTestableWidget(const LoginScreen()));
        await tester.pump(const Duration(milliseconds: 600));

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Email'),
          'asli@motocare.com',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Password'),
          'passwordSalah123',
        );

        await tester.tap(find.widgetWithText(ElevatedButton, 'Login'));
        // Tunggu SnackBar password-salah muncul (event loop nyata untuk query DB).
        final deadline = DateTime.now().add(const Duration(seconds: 15));
        while (find.byType(SnackBar).evaluate().isEmpty &&
            DateTime.now().isBefore(deadline)) {
          await tester.runAsync(
            () async => await Future.delayed(Duration.zero),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }

        expect(
          find.text(
            'Anda belum memiliki akun MotoCare. '
            'Silakan registrasi terlebih dahulu.',
          ),
          findsNothing,
        );
        expect(find.text('Password yang Anda masukkan salah.'), findsOneWidget);
      },
    );
  });

  group('ForgotPasswordScreen UI & Validasi:', () {
    testWidgets('Tampilan form lengkap dengan validasi field wajib', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        buildTestableWidget(const ForgotPasswordScreen()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pemulihan Password'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, 'Email'), findsOneWidget);
      expect(find.text('Kode Pemulihan (Recovery Code)'), findsOneWidget);
      expect(
        find.widgetWithText(TextFormField, 'Password Baru'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(TextFormField, 'Konfirmasi Password Baru'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(ElevatedButton, 'Ubah Password'),
        findsOneWidget,
      );

      // Scroll ke bawah agar tombol "Ubah Password" bisa ditekan
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -500),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(ElevatedButton, 'Ubah Password'));
      await tester.pumpAndSettle();

      expect(find.text('Masukkan email'), findsOneWidget);
      expect(find.text('Masukkan kode pemulihan'), findsOneWidget);
    });

    testWidgets('Validasi mismatch konfirmasi password', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        buildTestableWidget(const ForgotPasswordScreen()),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email'),
        'user@example.com',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Kode Pemulihan (Recovery Code)'),
        'A3K9M7P2',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password Baru'),
        'passwordBaru1',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Konfirmasi Password Baru'),
        'passwordBeda99',
      );

      // Scroll ke bawah agar tombol "Ubah Password" bisa ditekan
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -500),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(ElevatedButton, 'Ubah Password'));
      await tester.pumpAndSettle();

      expect(find.text('Password tidak sama'), findsOneWidget);
    });

    testWidgets('Alur ubah password berhasil menampilkan dialog sukses', (
      WidgetTester tester,
    ) async {
      final auth = AuthService();
      UserModel? user;
      await tester.runAsync(() async {
        user = await auth.registerUser(
          fullName: 'Budi Test',
          email: 'budi@example.com',
          password: 'passwordLama1',
        );
      });

      await tester.pumpWidget(
        buildTestableWidget(const ForgotPasswordScreen()),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email'),
        'budi@example.com',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Kode Pemulihan (Recovery Code)'),
        user!.recoveryCode!,
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password Baru'),
        'passwordBaru123',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Konfirmasi Password Baru'),
        'passwordBaru123',
      );

      // Scroll ke bawah agar tombol "Ubah Password" bisa ditekan
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -500),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(ElevatedButton, 'Ubah Password'));
      // _resetPassword() memicu query DB nyata (FakeAsync zone) — sediakan
      // event loop nyata untuk menyelesaikan bcrypt + query, lalu cek dialog.
      // Dialog sukses kini berisi recovery code baru (rotasi).
      final deadline = DateTime.now().add(const Duration(seconds: 20));
      while (!find.text('Password Berhasil Diubah').evaluate().isNotEmpty &&
          DateTime.now().isBefore(deadline)) {
        await tester.runAsync(() async => await Future.delayed(Duration.zero));
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(find.text('Password Berhasil Diubah'), findsOneWidget);
      // Dialog rotasi recovery code: recovery code baru ditampilkan (plaintext),
      // bukan hash.
      expect(
        find.text(
          'Kode pemulihan lama sudah tidak berlaku. Recovery code BARU Anda:',
        ),
        findsOneWidget,
      );
      expect(find.byType(SelectableText), findsOneWidget);
      expect(find.text('OK, Login Sekarang'), findsOneWidget);

      await tester.tap(find.text('OK, Login Sekarang'));
      // Pop dialog → LoginScreen re-mount → seed DB (bcrypt) berjalan di
      // FakeAsync zone. Tidak pakai pumpAndSettle (tak pernah settle).
      await tester.runAsync(() async => await Future.delayed(Duration.zero));
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
