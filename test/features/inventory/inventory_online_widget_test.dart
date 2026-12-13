import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:motocare/data/models/inventory_model.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/data/repositories/supabase_inventory_repository.dart';
import 'package:motocare/features/owner/inventory/add_edit_inventory_online_screen.dart';
import 'package:motocare/features/owner/inventory/inventory_list_online_screen.dart';

InventoryModel item({String id = 'i1', String name = 'Oli Mesin', int stock = 5, int minStock = 2}) =>
    InventoryModel(
      id: id,
      workshopId: 'w1',
      itemName: name,
      category: 'Oli & Pelumas',
      stock: stock,
      minimumStock: minStock,
      sellingPrice: 50000,
      buyingPrice: 30000,
      isArchived: false,
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('InventoryListOnlineScreen offline', () {
    testWidgets('menampilkan pesan Supabase belum terkonfigurasi', (tester) async {
      final repo = SupabaseInventoryRepository();
      await tester.pumpWidget(
        MaterialApp(
          home: InventoryListOnlineScreen(
            owner: UserModel(
              id: 1,
              fullName: 'Bengkel Test',
              email: 'bengkel@test.com',
              passwordHash: 'x',
              roles: const ['owner'],
              createdAt: DateTime.now().toIso8601String(),
            ),
            repository: repo,
            workshopId: 'w1',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Supabase'), findsOneWidget);
      expect(find.text('Tambah Barang'), findsOneWidget);
    });

    testWidgets('menampilkan empty state', (tester) async {
      final repo = _FakeInventoryRepository(items: []);
      await tester.pumpWidget(
        MaterialApp(
          home: InventoryListOnlineScreen(
            owner: UserModel(
              id: 1,
              fullName: 'Bengkel Test',
              email: 'bengkel@test.com',
              passwordHash: 'x',
              roles: const ['owner'],
              createdAt: DateTime.now().toIso8601String(),
            ),
            repository: repo,
            workshopId: 'w1',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Belum ada barang inventaris online.'), findsOneWidget);
    });
  });

  group('InventoryListOnlineScreen with data', () {
    testWidgets('menampilkan item dan indikator stok menipis', (tester) async {
      final repo = _FakeInventoryRepository(
        items: [item(stock: 1, minStock: 2)],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: InventoryListOnlineScreen(
            owner: UserModel(
              id: 1,
              fullName: 'Bengkel Test',
              email: 'bengkel@test.com',
              passwordHash: 'x',
              roles: const ['owner'],
              createdAt: DateTime.now().toIso8601String(),
            ),
            repository: repo,
            workshopId: 'w1',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Oli Mesin'), findsOneWidget);
      expect(find.textContaining('Stok Menipis'), findsOneWidget);
    });
  });

  group('AddEditInventoryOnlineScreen', () {
    testWidgets('menampilkan form tambah barang', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: AddEditInventoryOnlineScreen(
            owner: UserModel(
              id: 1,
              fullName: 'Bengkel Test',
              email: 'bengkel@test.com',
              passwordHash: 'x',
              roles: const ['owner'],
              createdAt: DateTime.now().toIso8601String(),
            ),
            workshopId: 'w1',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Tambah Barang'), findsOneWidget);
      expect(find.text('Nama Barang'), findsOneWidget);
      expect(find.text('Kode Barang / SKU'), findsOneWidget);
    });
  });

  group('InventoryListOnlineScreen session & FAB', () {
    testWidgets('FAB disembunyikan saat session online tidak tersedia',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: InventoryListOnlineScreen(
            owner: UserModel(
              id: 1,
              fullName: 'Bengkel Test',
              email: 'bengkel@test.com',
              passwordHash: 'x',
              roles: const ['owner'],
              createdAt: DateTime.now().toIso8601String(),
            ),
            repository: SupabaseInventoryRepository(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Supabase'), findsOneWidget);
      expect(find.text('Tambah Barang'), findsNothing);
    });

    testWidgets('FAB tampil saat workshopId tersedia', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: InventoryListOnlineScreen(
            owner: UserModel(
              id: 1,
              fullName: 'Bengkel Test',
              email: 'bengkel@test.com',
              passwordHash: 'x',
              roles: const ['owner'],
              createdAt: DateTime.now().toIso8601String(),
            ),
            repository: _FakeInventoryRepository(items: [item()]),
            workshopId: 'w1',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Tambah Barang'), findsOneWidget);
    });

    testWidgets(
        'error bengkel online & FAB sembunyi bila session ada tapi '
        'belum ada bengkel', (tester) async {
      SharedPreferences.setMockInitialValues({
        'session_online_user_id': 'owner-uuid-1',
      });
      await tester.pumpWidget(
        MaterialApp(
          home: InventoryListOnlineScreen(
            owner: UserModel(
              id: 1,
              fullName: 'Bengkel Test',
              email: 'bengkel@test.com',
              passwordHash: 'x',
              roles: const ['owner'],
              createdAt: DateTime.now().toIso8601String(),
            ),
            repository: _FakeInventoryRepository(items: []),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Belum ada bengkel online'), findsOneWidget);
      expect(find.text('Tambah Barang'), findsNothing);
    });
  });
}

class _FakeInventoryRepository extends SupabaseInventoryRepository {
  _FakeInventoryRepository({required this.items})
      : super(clientOverride: null);

  final List<InventoryModel> items;

  @override
  bool get isOnline => true;

  @override
  Future<List<InventoryModel>> listForWorkshop(String workshopId) async =>
      items;
}
