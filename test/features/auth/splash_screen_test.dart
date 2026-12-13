import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:motocare/features/auth/screens/splash_screen.dart';
import 'package:motocare/services/mode_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('Splash screen tampil dengan logo dan nama', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: SplashScreen()));
    await tester.pump();

    expect(find.text('MotoCare'), findsOneWidget);
    expect(find.byIcon(Icons.motorcycle), findsOneWidget);
  });

  testWidgets(
    'Splash screen menampilkan tombol Masuk setelah restore session kosong',
    (WidgetTester tester) async {
      await tester.pumpWidget(const MaterialApp(home: SplashScreen()));
      await tester.pump();

      // Tunggu restoreSession selesai (secara asinkron)
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      expect(find.text('Masuk'), findsOneWidget);
    },
  );

  testWidgets('ModeService metode session tersedia untuk splash screen', (
    tester,
  ) async {
    final modeService = ModeService.instance;
    expect(await modeService.hasActiveSession(), isA<bool>());
    expect(await modeService.getActiveMode(), isA<String?>());
  });
}
