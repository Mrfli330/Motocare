import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:motocare/data/database/database_helper.dart';
import 'package:motocare/data/repositories/inventory_repository.dart';
import 'package:motocare/data/models/inventory_item_model.dart';

/// Test ini memakai database SQLite bawaan DatabaseHelper (file sqflite_common_ffi).
/// Data dibersihkan tiap test, tidak menyentuh data pengguna nyata di perangkat.
void main() {
  late InventoryRepository repo;

  // Lepas handle DB tiap test agar file test lain yang berjalan paralel
  // tidak terkena SQLITE_LOCKED pada file database yang sama.
  tearDown(() async {
    await DatabaseHelper.instance.close();
  });

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    // Database khusus file test ini agar tidak bentrok dengan file test lain
    // (flutter test default menjalankan beberapa file test secara paralel).
    await DatabaseHelper.instance.close();
    DatabaseHelper.setDatabaseFileNameForTest('motocare_inv_test.db');
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.close();
  });

  setUp(() async {
    // Pastikan skema dibuat (onCreate) sebelum membersihkan.
    await DatabaseHelper.instance.database;
    final db = await DatabaseHelper.instance.database;
    await db.delete('stock_transactions');
    await db.delete('inventory');
    await db.delete('users');
    repo = InventoryRepository();
  });

  Future<int> seedOwner(String email) async {
    final db = await DatabaseHelper.instance.database;
    return db.insert('users', {
      'full_name': 'Owner Test',
      'email': email,
      'password_hash': 'x',
      'roles': 'owner',
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  test('transaksi IN dan OUT tersimpan otomatis dan urut terbaru', () async {
    final ownerId = await seedOwner('owner1@test.local');
    final itemId = await repo.insertItem(
      InventoryItem(
        ownerId: ownerId,
        itemName: 'Oli Mesin',
        category: 'Oli & Pelumas',
        itemCode: 'OLI-01',
        stock: 0,
        createdAt: DateTime.now().toIso8601String(),
      ),
    );

    await repo.stockIn(
      inventoryId: itemId,
      ownerId: ownerId,
      quantity: 10,
      date: '2026-01-10',
      notes: 'Stok awal',
    );
    await repo.stockOut(
      inventoryId: itemId,
      ownerId: ownerId,
      quantity: 3,
      date: '2026-01-11',
    );

    final txs = await repo.getTransactions(ownerId);
    expect(txs.length, 2);
    expect(txs.first.transactionType, 'OUT');
    expect(txs.first.quantity, 3);
    expect(txs.last.transactionType, 'IN');
    expect(txs.last.quantity, 10);

    final item = (await repo.getAll(ownerId)).first;
    expect(item.stock, 7);
  });

  test('hapus transaksi membalik stok dan menghapus riwayat', () async {
    final ownerId = await seedOwner('owner2@test.local');
    final itemId = await repo.insertItem(
      InventoryItem(
        ownerId: ownerId,
        itemName: 'Busi',
        category: 'Busi',
        itemCode: 'BS-01',
        stock: 5,
        createdAt: DateTime.now().toIso8601String(),
      ),
    );

    await repo.stockIn(
      inventoryId: itemId,
      ownerId: ownerId,
      quantity: 4,
      date: '2026-02-01',
    );
    expect((await repo.getAll(ownerId)).first.stock, 9);

    final txs = await repo.getTransactions(ownerId);
    await repo.deleteTransaction(txs.first.id!, ownerId);

    expect((await repo.getAll(ownerId)).first.stock, 5);
    expect((await repo.getTransactions(ownerId)).isEmpty, isTrue);
  });

  test('ubah stok pada form edit barang mencatat riwayat transaksi', () async {
    final ownerId = await seedOwner('owner3@test.local');
    final itemId = await repo.insertItem(
      InventoryItem(
        ownerId: ownerId,
        itemName: 'Filter Udara',
        category: 'Filter',
        itemCode: 'FLT-01',
        stock: 10,
        createdAt: DateTime.now().toIso8601String(),
      ),
    );

    // Simulasi ubah stok 10 -> 15 (delta +5)
    await repo.updateItem(
      (await repo.getAll(ownerId)).first.copyWith(stock: 15),
    );
    await repo.recordStockAdjustment(
      inventoryId: itemId,
      ownerId: ownerId,
      delta: 5,
      date: '2026-03-01',
    );

    final txs = await repo.getTransactions(ownerId);
    expect(txs.length, 1);
    expect(txs.first.transactionType, 'IN');
    expect(txs.first.quantity, 5);
    expect((await repo.getAll(ownerId)).first.stock, 15);

    // Simulasi ubah stok 15 -> 12 (delta -3)
    await repo.updateItem(
      (await repo.getAll(ownerId)).first.copyWith(stock: 12),
    );
    await repo.recordStockAdjustment(
      inventoryId: itemId,
      ownerId: ownerId,
      delta: -3,
      date: '2026-03-02',
    );

    final all = await repo.getTransactions(ownerId);
    expect(all.length, 2);
    expect(all.first.transactionType, 'OUT');
    expect(all.first.quantity, 3);
    expect(all.last.transactionType, 'IN');
    expect((await repo.getAll(ownerId)).first.stock, 12);
  });

  test('recordStockAdjustment mengabaikan delta nol', () async {
    final ownerId = await seedOwner('owner4@test.local');
    final itemId = await repo.insertItem(
      InventoryItem(
        ownerId: ownerId,
        itemName: 'Oli Mesin',
        category: 'Oli & Pelumas',
        itemCode: 'OLI-02',
        stock: 5,
        createdAt: DateTime.now().toIso8601String(),
      ),
    );
    await repo.recordStockAdjustment(
      inventoryId: itemId,
      ownerId: ownerId,
      delta: 0,
      date: '2026-03-01',
    );
    expect(await repo.getTransactions(ownerId), isEmpty);
  });
}
