import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/data/models/inventory_model.dart';

void main() {
  group('InventoryModel', () {
    test('fromJson parses snake_case row', () {
      final model = InventoryModel.fromJson({
        'id': '11111111-1111-1111-1111-111111111111',
        'workshop_id': '22222222-2222-2222-2222-222222222222',
        'item_name': 'Oli',
        'category': 'sparepart',
        'item_code': 'OIL-1',
        'stock': 5,
        'minimum_stock': 1,
        'selling_price': 1000,
        'buying_price': 500,
        'description': null,
        'is_archived': false,
        'created_at': '2026-12-08T00:00:00Z',
        'updated_at': null,
      });
      expect(model.id, '11111111-1111-1111-1111-111111111111');
      expect(model.workshopId, '22222222-2222-2222-2222-222222222222');
      expect(model.itemName, 'Oli');
      expect(model.stock, 5);
      expect(model.isArchived, false);
    });

    test('fromJson handles null description and item_code', () {
      final model = InventoryModel.fromJson({
        'id': 'i1',
        'workshop_id': 'w1',
        'item_name': 'Karet',
        'category': 'sparepart',
        'item_code': null,
        'stock': 0,
        'minimum_stock': 0,
        'selling_price': 0,
        'buying_price': 0,
        'description': null,
        'is_archived': false,
        'created_at': null,
        'updated_at': null,
      });
      expect(model.description, isNull);
      expect(model.itemCode, isNull);
    });

    test('toInsertMap includes required fields only', () {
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
      final map = model.toInsertMap();
      expect(map['workshop_id'], 'w1');
      expect(map['item_name'], 'Oli');
      expect(map['stock'], 5);
      expect(map['category'], 'sparepart');
      expect(map.containsKey('description'), false);
    });
  });
}
