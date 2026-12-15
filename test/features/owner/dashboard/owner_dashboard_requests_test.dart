import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/features/owner/dashboard/owner_dashboard_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'Owner dashboard menampilkan kartu Laporan Masuk (loading/offline)',
    (tester) async {
      final owner = UserModel(
        id: 1,
        fullName: 'Owner',
        email: 'owner@example.com',
        passwordHash: 'x',
        roles: ['owner'],
        createdAt: DateTime.now().toIso8601String(),
      );
      await tester.pumpWidget(
        MaterialApp(home: OwnerDashboardScreen(owner: owner)),
      );
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pumpAndSettle();

      // Kartu Laporan Masuk dan tombol Tambah Lokasi Bengkel ada di tree.
      expect(find.text('Laporan Masuk'), findsOneWidget);
      expect(find.text('Tambah Lokasi Bengkel'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
