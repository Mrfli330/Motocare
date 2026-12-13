import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/data/models/inventory_model.dart';
import 'package:motocare/data/models/stock_transaction_model.dart';
import 'package:motocare/data/repositories/supabase_inventory_repository.dart';

void main() {
  InventoryModel item({String name = 'Oli', int stock = 5}) => InventoryModel(
        id: '',
        workshopId: 'w1',
        itemName: name,
        category: 'sparepart',
        itemCode: null,
        stock: stock,
        minimumStock: 1,
        sellingPrice: 1000,
        buyingPrice: 500,
        description: null,
        isArchived: false,
        createdAt: null,
        updatedAt: null,
      );

  group('SupabaseInventoryRepository offline', () {
    test('isOnline false when client null', () {
      final repo = SupabaseInventoryRepository();
      expect(repo.isOnline, false);
    });

    test('listForWorkshop returns empty when offline', () async {
      final repo = SupabaseInventoryRepository();
      expect(await repo.listForWorkshop('w1'), isEmpty);
    });

    test('add throws when offline', () {
      final repo = SupabaseInventoryRepository();
      expect(() => repo.add(item()), throwsA(isA<Exception>()));
    });

    test('recordTransaction throws when offline', () {
      final repo = SupabaseInventoryRepository();
      final tx = StockTransactionModel(
        id: '',
        inventoryId: 'i1',
        workshopId: 'w1',
        transactionType: StockTransactionType.inFlow,
        quantity: 5,
      );
      expect(() => repo.recordTransaction(tx), throwsA(isA<Exception>()));
    });
  });

  group('SupabaseInventoryRepository stock safety', () {
    test('out quantity guard helper rejects negative next stock', () {
      final next = SupabaseInventoryRepository.applyDelta(
        currentStock: 3,
        transaction: StockTransactionModel(
          id: '',
          inventoryId: 'i1',
          workshopId: 'w1',
          transactionType: StockTransactionType.outFlow,
          quantity: 5,
        ),
      );
      expect(next, -2);
      expect(SupabaseInventoryRepository.isValidDeltaResult(next), false);
    });

    test('applyDelta in transaction increases stock', () {
      final next = SupabaseInventoryRepository.applyDelta(
        currentStock: 3,
        transaction: StockTransactionModel(
          id: '',
          inventoryId: 'i1',
          workshopId: 'w1',
          transactionType: StockTransactionType.inFlow,
          quantity: 7,
        ),
      );
      expect(next, 10);
      expect(SupabaseInventoryRepository.isValidDeltaResult(next), true);
    });

    test('applyDelta adjustment may go negative only via adjustment type', () {
      final next = SupabaseInventoryRepository.applyDelta(
        currentStock: 2,
        transaction: StockTransactionModel(
          id: '',
          inventoryId: 'i1',
          workshopId: 'w1',
          transactionType: StockTransactionType.adjustment,
          quantity: -4,
        ),
      );
      expect(next, -2);
      expect(SupabaseInventoryRepository.isValidDeltaResult(next), false);
    });
  });
}
