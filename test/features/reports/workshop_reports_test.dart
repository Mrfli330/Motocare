import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/data/models/inventory_item_model.dart';
import 'package:motocare/data/models/stock_transaction_model.dart';
import 'package:motocare/features/reports/period_filter.dart';
import 'package:motocare/features/reports/workshop_report_data.dart';

void main() {
  group('PeriodFilter', () {
    test('rentang normal: tanggal dalam rentang inklusif', () {
      final pf = PeriodFilter(
        startDate: DateTime(2024, 6, 1),
        endDate: DateTime(2024, 6, 30),
      );
      expect(pf.contains('2024-06-15T10:00:00'), isTrue);
      expect(pf.contains('2024-06-01T00:00:00'), isTrue);
      expect(pf.contains('2024-06-30T23:59:59'), isTrue);
      expect(pf.contains('2024-05-31T23:59:59'), isFalse);
      expect(pf.contains('2024-07-01T00:00:00'), isFalse);
    });

    test('satu hari: start == end, inklusif sepanjang hari', () {
      final pf = PeriodFilter(
        startDate: DateTime(2024, 6, 15),
        endDate: DateTime(2024, 6, 15),
      );
      expect(pf.contains('2024-06-15T00:00:00'), isTrue);
      expect(pf.contains('2024-06-15T12:00:00'), isTrue);
      expect(pf.contains('2024-06-15T23:59:59'), isTrue);
      expect(pf.contains('2024-06-14T23:59:59'), isFalse);
      expect(pf.contains('2024-06-16T00:00:00'), isFalse);
    });

    test('validasi: end sebelum start ditolak', () {
      final pf = PeriodFilter(
        startDate: DateTime(2024, 6, 30),
        endDate: DateTime(2024, 6, 1),
      );
      expect(pf.isValid, isFalse);
      expect(pf.validationError, isNotNull);
    });

    test('null start/end berarti semua waktu', () {
      final pf = PeriodFilter();
      expect(pf.contains('2020-01-01T00:00:00'), isTrue);
      expect(pf.contains('2099-12-31T00:00:00'), isTrue);
      expect(pf.isValid, isTrue);
    });

    test('format ISO tidak valid dianggap termasuk', () {
      final pf = PeriodFilter(
        startDate: DateTime(2024, 6, 1),
        endDate: DateTime(2024, 6, 30),
      );
      expect(pf.contains('bukan-tanggal'), isTrue);
    });

    test('label format tanggal', () {
      final pf = PeriodFilter(
        startDate: DateTime(2024, 6, 1),
        endDate: DateTime(2024, 6, 30),
      );
      final label = pf.label((iso) => iso.substring(0, 10));
      expect(label, contains('2024-06-01'));
      expect(label, contains('2024-06-30'));
    });
  });

  group('WorkshopReportData', () {
    final items = [
      InventoryItem(
        id: 1,
        ownerId: 1,
        itemName: 'Oli A',
        itemCode: 'A1',
        category: 'Oli',
        stock: 10,
        minimumStock: 2,
        buyingPrice: 10000,
        sellingPrice: 15000,
        createdAt: '2024-01-01',
        updatedAt: '2024-01-01',
      ),
      InventoryItem(
        id: 2,
        ownerId: 1,
        itemName: 'Busi B',
        itemCode: 'B2',
        category: 'Busi',
        stock: 0,
        minimumStock: 1,
        buyingPrice: 5000,
        sellingPrice: 8000,
        createdAt: '2024-01-01',
        updatedAt: '2024-01-01',
      ),
    ];

    final transactions = [
      StockTransaction(
        id: 1,
        inventoryId: 1,
        ownerId: 1,
        transactionDate: '2024-06-10T09:00:00',
        transactionType: 'IN',
        quantity: 5,
        notes: 'Restok',
        createdAt: '2024-06-10',
      ),
      StockTransaction(
        id: 2,
        inventoryId: 1,
        ownerId: 1,
        transactionDate: '2024-06-20T14:00:00',
        transactionType: 'OUT',
        quantity: 2,
        notes: 'Pakai',
        createdAt: '2024-06-20',
      ),
    ];

    final data = WorkshopReportData(
      items: items,
      transactions: transactions,
      period: PeriodFilter(
        startDate: DateTime(2024, 6, 1),
        endDate: DateTime(2024, 6, 30),
      ),
    );

    test('hitung stok masuk/keluar & nilai', () {
      expect(data.incomingQuantity, 5);
      expect(data.outgoingQuantity, 2);
      expect(data.totalQuantity, 10);
      expect(data.inventoryCostValue, 10 * 10000);
      expect(data.inventorySellValue, 10 * 15000);
      expect(data.outOfStockCount, 1);
      expect(data.lowStockItems.length, 0);
    });
  });
}
