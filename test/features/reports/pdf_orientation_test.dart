import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/data/models/inventory_item_model.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/features/reports/pdf_service.dart' show PdfOrientation;
import 'package:motocare/features/reports/pdf_workshop_service.dart';

/// Mengambil /MediaBox halaman pertama dari byte PDF (dokumen tidak
/// dikompresi pada level objek), untuk memverifikasi orientasi halaman.
String? _firstMediaBox(Uint8List bytes) {
  final text = String.fromCharCodes(bytes);
  final m = RegExp(
    r'/MediaBox\s*\[\s*([\d.]+)\s+([\d.]+)\s+([\d.]+)\s+([\d.]+)\s*\]',
  ).firstMatch(text);
  if (m == null) return null;
  return '${m.group(3)}x${m.group(4)}';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final owner = UserModel(
    id: 1,
    fullName: 'Owner Test',
    email: 'owner@test.local',
    passwordHash: 'x',
    roles: ['owner'],
    createdAt: '2026-01-01T00:00:00Z',
  );
  final items = [
    InventoryItem(
      id: 1,
      ownerId: 1,
      itemName: 'Oli Mesin',
      category: 'Oli & Pelumas',
      itemCode: 'OLI-01',
      stock: 10,
      minimumStock: 2,
      sellingPrice: 20000,
      buyingPrice: 15000,
      createdAt: '2026-01-01T00:00:00Z',
    ),
  ];

  test('orientasi PDF workshop portrait != landscape', () async {
    final service = PdfWorkshopService();
    final portrait = await service.generateWorkshopReport(
      owner: owner,
      items: items,
      transactions: const [],
      orientation: PdfOrientation.portrait,
    );
    final landscape = await service.generateWorkshopReport(
      owner: owner,
      items: items,
      transactions: const [],
      orientation: PdfOrientation.landscape,
    );

    final pBox = _firstMediaBox(portrait);
    final lBox = _firstMediaBox(landscape);
    expect(pBox, isNotNull);
    expect(lBox, isNotNull);
    expect(pBox, isNot(equals(lBox)));

    final pDims = pBox!.split('x').map(double.parse).toList();
    final lDims = lBox!.split('x').map(double.parse).toList();
    expect(pDims[1], greaterThan(pDims[0]), reason: 'portrait harus vertikal');
    expect(
      lDims[0],
      greaterThan(lDims[1]),
      reason: 'landscape harus horizontal',
    );
  });
}
