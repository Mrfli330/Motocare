import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/data/models/inventory_model.dart';
import 'package:motocare/data/models/stock_transaction_model.dart';
import 'package:motocare/data/repositories/supabase_inventory_repository.dart';

void main() {
  group('SupabaseInventoryRepository offline', () {
    test('isOnline false when client null', () {
      final repo = SupabaseInventoryRepository();
      expect(repo.isOnline, false);
    });

    test('listForWorkshop returns empty when offline', () async {
      final repo = SupabaseInventoryRepository();
      final list = await repo.listForWorkshop('ws-1');
      expect(list, isEmpty);
    });

    test('add throws when offline', () async {
      final repo = SupabaseInventoryRepository();
      final model = InventoryModel(
        id: 'i1',
        workshopId: 'w1',
        itemName: 'Oli',
        category: 'sparepart',
        itemCode: null,
        stock: 5,
        minimumStock: 1,
        sellingPrice: 1000,
        buyingPrice: 500,
        description: null,
        isArchived: false,
        createdAt: null,
        updatedAt: null,
      );
      expect(
        () => repo.add(model),
        throwsA(isA<Exception>()),
      );
    });

    test('recordTransaction throws when offline', () async {
      final repo = SupabaseInventoryRepository();
      final tx = StockTransactionModel(
        id: '',
        inventoryId: 'i1',
        workshopId: 'w1',
        transactionType: StockTransactionType.inFlow,
        quantity: 5,
      );
      expect(
        () => repo.recordTransaction(tx),
        throwsA(isA<Exception>()),
      );
    });
  });
}
