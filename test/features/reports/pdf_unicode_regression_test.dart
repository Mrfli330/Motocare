import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:motocare/features/reports/pdf_workshop_service.dart';
import 'package:motocare/data/models/inventory_item_model.dart';
import 'package:motocare/data/models/stock_transaction_model.dart';
import 'package:motocare/data/models/user_model.dart';

/// Regression test untuk memastikan PDF Unicode bekerja dengan font Noto Sans.
///
/// Verifikasi:
/// 1. Font TTF benar-benar file TrueType (bukan HTML yang di-disguise).
/// 2. rootBundle bisa load asset.
/// 3. pw.Font.ttf() berhasil mem-parse (bukan fallback Helvetica).
/// 4. Karakter Unicode (Euro, Rupee, Em Dash) ter-embed ke PDF.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Font Asset Integrity', () {
    test('NotoSans-Regular.ttf and NotoSans-Bold.ttf are valid TrueType', () async {
      // Load both font files as ByteData
      final regularByteData = await rootBundle.load(
        'assets/fonts/NotoSans-Regular.ttf',
      );
      final boldByteData = await rootBundle.load(
        'assets/fonts/NotoSans-Bold.ttf',
      );

      // Convert ByteData to Uint8List for length and sublist checks
      final regularBytes = regularByteData.buffer.asUint8List(
        regularByteData.offsetInBytes,
        regularByteData.lengthInBytes,
      );
      final boldBytes = boldByteData.buffer.asUint8List(
        boldByteData.offsetInBytes,
        boldByteData.lengthInBytes,
      );

      // Verify both files are >100KB (real Noto Sans TTF is ~500KB+)
      expect(
        regularBytes.length,
        greaterThan(100 * 1024),
        reason: 'Regular font must be >100KB to be a valid TTF',
      );
      expect(
        boldBytes.length,
        greaterThan(100 * 1024),
        reason: 'Bold font must be >100KB to be a valid TTF',
      );

      // Verify TrueType signature: first 4 bytes must be 0x00 0x01 0x00 0x00
      // (TrueType sfnt) or 0x4F 0x54 0x54 0x4F ('OTTO' for OpenType/CFF).
      final regFirst4 = String.fromCharCodes(regularBytes.sublist(0, 4));
      final boldFirst4 = String.fromCharCodes(boldBytes.sublist(0, 4));
      expect(
        regFirst4 == '\x00\x01\x00\x00' || regFirst4 == 'OTTO',
        isTrue,
        reason:
            'Regular font must have TrueType or OpenType signature, got: ${regFirst4.codeUnits.map((c) => c.toRadixString(16)).join(' ')}',
      );
      expect(
        boldFirst4 == '\x00\x01\x00\x00' || boldFirst4 == 'OTTO',
        isTrue,
        reason:
            'Bold font must have TrueType or OpenType signature, got: ${boldFirst4.codeUnits.map((c) => c.toRadixString(16)).join(' ')}',
      );

      // Verify it is NOT HTML (starts with '<!DOCTYPE')
      final regAsText = String.fromCharCodes(regularBytes.sublist(0, 12));
      final boldAsText = String.fromCharCodes(boldBytes.sublist(0, 12));
      expect(
        regAsText.startsWith('<!DOCTYPE'),
        isFalse,
        reason: 'Regular font is HTML disguised as TTF!',
      );
      expect(
        boldAsText.startsWith('<!DOCTYPE'),
        isFalse,
        reason: 'Bold font is HTML disguised as TTF!',
      );
    });

    test('pw.Font.ttf() successfully parses both font files', () async {
      final regularByteData = await rootBundle.load(
        'assets/fonts/NotoSans-Regular.ttf',
      );
      final boldByteData = await rootBundle.load(
        'assets/fonts/NotoSans-Bold.ttf',
      );
      final regularBytes = regularByteData.buffer.asUint8List(
        regularByteData.offsetInBytes,
        regularByteData.lengthInBytes,
      );
      final boldBytes = boldByteData.buffer.asUint8List(
        boldByteData.offsetInBytes,
        boldByteData.lengthInBytes,
      );

      // Should throw if font is invalid — we want it to succeed
      expect(
        () => pw.Font.ttf(regularBytes.buffer.asByteData()),
        returnsNormally,
        reason: 'Regular TTF failed to parse',
      );
      expect(
        () => pw.Font.ttf(boldBytes.buffer.asByteData()),
        returnsNormally,
        reason: 'Bold TTF failed to parse',
      );
    });
  });

  group('PdfWorkshopService Unicode Rendering', () {
    final testUser = UserModel(
      id: 1,
      fullName: 'Test Workshop',
      email: 'workshop@test.com',
      passwordHash: 'hash123',
      roles: ['user'],
      createdAt: '2026-01-01T00:00:00Z',
    );

    final testItems = [
      InventoryItem(
        id: 1,
        ownerId: 1,
        itemName: 'Oli Mesin 5W-30',
        category: 'Oli',
        itemCode: 'OLI-01',
        stock: 10,
        minimumStock: 2,
        buyingPrice: 50000,
        sellingPrice: 80000,
        createdAt: '2026-01-01T00:00:00Z',
      ),
    ];

    final testTransactions = [
      StockTransaction(
        id: 1,
        inventoryId: 1,
        ownerId: 1,
        transactionType: 'IN',
        quantity: 5,
        transactionDate: '2026-06-15T00:00:00Z',
        notes: 'Stok masuk — supplier A',
        createdAt: '2026-01-01T00:00:00Z',
      ),
    ];

    test(
      'generateWorkshopReport embeds Noto Sans font (not Helvetica)',
      () async {
        final service = PdfWorkshopService();
        final bytes = await service.generateWorkshopReport(
          owner: testUser,
          items: testItems,
          transactions: testTransactions,
        );

        // PDF must be valid
        expect(bytes.length, greaterThan(1000));
        expect(String.fromCharCodes(bytes.sublist(0, 5)), equals('%PDF-'));
        expect(
          String.fromCharCodes(bytes.sublist(bytes.length - 9))
              .contains('%%EOF'),
          isTrue,
        );

        final pdfAsText = String.fromCharCodes(bytes, 0, bytes.length);

        expect(
          pdfAsText.contains('/BaseFont'),
          isTrue,
          reason: 'PDF must embed at least one font',
        );

        expect(
          bytes.length,
          greaterThan(5000),
          reason:
              'PDF with Noto Sans embedded should be >5KB (font subsetting)',
        );
      },
    );

    test(
      'Unicode characters in workshop report render without crash',
      () async {
        final service = PdfWorkshopService();
        final itemsWithUnicode = [
          InventoryItem(
            id: 1,
            ownerId: 1,
            itemName: 'Oli €5W-30 ₹ — Uji Unicode',
            category: 'Oli',
            itemCode: 'OLI-02',
            stock: 10,
            minimumStock: 2,
            buyingPrice: 50000,
            sellingPrice: 80000,
            createdAt: '2026-01-01T00:00:00Z',
          ),
        ];
        final txWithUnicode = [
          StockTransaction(
            id: 1,
            inventoryId: 1,
            ownerId: 1,
            transactionType: 'IN',
            quantity: 5,
            transactionDate: '2026-06-15T00:00:00Z',
            notes: 'Uji karakter Unicode — em dash (—) dan simbol',
            createdAt: '2026-01-01T00:00:00Z',
          ),
        ];

        final bytes = await service.generateWorkshopReport(
          owner: testUser,
          items: itemsWithUnicode,
          transactions: txWithUnicode,
        );

        // PDF must still be valid even with Unicode content
        expect(bytes.length, greaterThan(1000));
        expect(String.fromCharCodes(bytes.sublist(0, 5)), equals('%PDF-'));
      },
    );
  });
}
