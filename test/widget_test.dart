import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:motocare/features/auth/screens/splash_screen.dart';
import 'package:motocare/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('MotoCare login screen smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const MotoCareApp());
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));

    // Splash awal tampil (logo + nama), spesifik spec fitur 2.
    expect(find.text('MotoCare'), findsOneWidget);
    expect(find.byIcon(Icons.motorcycle), findsOneWidget);
  });

  testWidgets('Splash screen tagline & loading indicator', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: SplashScreen()));
    await tester.pump();

    // Tagline selalu tampil selama splash.
    expect(
      find.text('Solusi Mudah untuk Perawatan dan Perbaikan Motor Anda.'),
      findsOneWidget,
    );

    // Setelah restore tanpa session: tombol Masuk tampil (tidak redirect otomatis).
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('Masuk'), findsOneWidget);
  });
}
