import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/data/models/stock_transaction_model.dart';

void main() {
  group('StockTransactionModel', () {
    test('fromJson parses row with in transaction', () {
      final model = StockTransactionModel.fromJson({
        'id': 't1',
        'inventory_id': 'i1',
        'workshop_id': 'w1',
        'transaction_type': 'in',
        'quantity': 10,
        'transaction_date': '2026-12-08T00:00:00Z',
        'notes': 'Restock',
        'created_at': '2026-12-08T00:00:00Z',
      });
      expect(model.id, 't1');
      expect(model.inventoryId, 'i1');
      expect(model.transactionType, StockTransactionType.inFlow);
      expect(model.quantity, 10);
    });

    test('signedQuantity is positive for in and negative for out', () {
      final inTx = StockTransactionModel(
        id: 't1',
        inventoryId: 'i1',
        workshopId: 'w1',
        transactionType: StockTransactionType.inFlow,
        quantity: 7,
        transactionDate: null,
        notes: null,
        createdAt: null,
      );
      expect(inTx.signedQuantity, 7);

      final outTx = StockTransactionModel(
        id: 't2',
        inventoryId: 'i1',
        workshopId: 'w1',
        transactionType: StockTransactionType.outFlow,
        quantity: 3,
        transactionDate: null,
        notes: null,
        createdAt: null,
      );
      expect(outTx.signedQuantity, -3);
    });

    test('signedQuantity for adjustment is the signed quantity itself', () {
      final tx = StockTransactionModel(
        id: 't3',
        inventoryId: 'i1',
        workshopId: 'w1',
        transactionType: StockTransactionType.adjustment,
        quantity: -4,
        transactionDate: null,
        notes: null,
        createdAt: null,
      );
      expect(tx.signedQuantity, -4);
    });

    test('toInsertMap uses snake_case type codes', () {
      final model = StockTransactionModel(
        id: 't1',
        inventoryId: 'i1',
        workshopId: 'w1',
        transactionType: StockTransactionType.outFlow,
        quantity: 2,
        transactionDate: null,
        notes: null,
        createdAt: null,
      );
      final map = model.toInsertMap();
      expect(map['transaction_type'], 'out');
      expect(map['quantity'], 2);
      expect(map['inventory_id'], 'i1');
      expect(map.containsKey('notes'), false);
    });
  });
}
