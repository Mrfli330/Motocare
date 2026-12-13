import 'dart:io' show File;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/data/models/inventory_item_model.dart';
import 'package:motocare/data/models/stock_transaction_model.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/features/owner/dashboard/workshop_excel_preview_screen.dart';
import 'package:motocare/features/owner/dashboard/workshop_word_preview_screen.dart';
import 'package:motocare/features/reports/excel_workshop_service.dart';
import 'package:motocare/features/reports/pdf_service.dart' show PdfOrientation;
import 'package:motocare/features/reports/pdf_workshop_service.dart';
import 'package:motocare/features/reports/period_filter.dart';
import 'package:motocare/features/reports/workshop_report_data.dart';
import 'package:motocare/features/reports/word_workshop_service.dart';

void main() {
  final user = UserModel(
    id: 1,
    fullName: 'Owner Bengkel',
    email: 'owner@example.com',
    passwordHash: 'x',
    roles: const ['owner'],
    createdAt: '2024-01-01',
  );

  final items = [
    InventoryItem(
      id: 1,
      ownerId: 1,
      itemName: 'Oli Mesin',
      itemCode: 'OLI-01',
      category: 'Oli',
      stock: 10,
      minimumStock: 2,
      buyingPrice: 10000,
      sellingPrice: 15000,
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
  ];

  final period = PeriodFilter(
    startDate: DateTime(2024, 6, 1),
    endDate: DateTime(2024, 6, 30),
  );

  final data = WorkshopReportData(
    items: items,
    transactions: transactions,
    period: period,
  );

  testWidgets('Pratinjau Word: menampilkan data dan periode', (tester) async {
    final templateBytes = File('assets/report_template.docx').readAsBytesSync();
    final docx = (await WordWorkshopService().generateFromTemplate(
      owner: user,
      data: data,
      templateBytes: templateBytes,
    ))!;

    await tester.pumpWidget(
      MaterialApp(
        home: WorkshopWordPreviewScreen(
          docxBytes: docx,
          owner: user,
          startDate: period.startDate,
          endDate: period.endDate,
        ),
      ),
    );

    expect(find.text('Pratinjau Word'), findsOneWidget);
    expect(find.text('Pemilik: Owner Bengkel'), findsOneWidget);
    expect(find.textContaining('1 Juni 2024'), findsWidgets);
  });

  testWidgets('Pratinjau Excel: menampilkan sheet, header, dan isi tabel', (
    tester,
  ) async {
    final xlsx = ExcelWorkshopService().generateWorkshopReport(
      owner: user,
      data: data,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: WorkshopExcelPreviewScreen(
          xlsxBytes: xlsx,
          owner: user,
          startDate: period.startDate,
          endDate: period.endDate,
        ),
      ),
    );

    expect(find.text('Pratinjau Excel'), findsOneWidget);
    expect(find.text('Pemilik: Owner Bengkel'), findsOneWidget);
    // Nama sheet ditampilkan.
    expect(find.textContaining('Ringkasan'), findsWidgets);
    // Header tabel ditampilkan.
    expect(find.text('Metrik'), findsOneWidget);
    // Isi tabel ditampilkan.
    expect(find.text('Total Barang'), findsOneWidget);
  });

  testWidgets('Pratinjau PDF: masukan bytes preview valid', (tester) async {
    final pdf = await PdfWorkshopService().generateWorkshopReportFromData(
      owner: user,
      data: data,
      orientation: PdfOrientation.portrait,
    );

    // Pratinjau PDF memakai PdfPreview (package printing) yang membutuhkan
    // platform channel; di widget test hanya bytes masukannya yang diverifikasi.
    expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    expect(pdf.length, greaterThan(500));
  });
}
