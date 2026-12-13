import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/features/workshops/workshop_map_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('WorkshopMapScreen', () {
    testWidgets('menampilkan search bar, filter jarak, dan daftar kosong', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: WorkshopMapScreen(
            user: UserModel(
              id: 1,
              fullName: 'Budi',
              email: 'budi@example.com',
              passwordHash: 'x',
              roles: const ['user'],
              createdAt: DateTime.now().toIso8601String(),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      // Search bar & filter jarak
      expect(find.text('Cari nama atau alamat bengkel'), findsOneWidget);
      expect(find.text('Jarak: '), findsOneWidget);
      expect(find.text('Semua'), findsOneWidget);
      expect(find.text('5 km'), findsOneWidget);
      expect(find.text('10 km'), findsOneWidget);
      expect(find.text('25 km'), findsOneWidget);

      // Empty state karena tanpa Supabase
      expect(find.text('Tidak ada bengkel yang ditemukan.'), findsOneWidget);
    });

    testWidgets('tombol Lokasi Saya terlihat', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: WorkshopMapScreen(
            user: UserModel(
              id: 1,
              fullName: 'Budi',
              email: 'budi@example.com',
              passwordHash: 'x',
              roles: const ['user'],
              createdAt: DateTime.now().toIso8601String(),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byIcon(Icons.my_location), findsWidgets);
    });
  });
}
