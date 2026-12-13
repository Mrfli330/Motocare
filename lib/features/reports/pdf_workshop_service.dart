import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:motocare/data/models/inventory_item_model.dart';
import 'package:motocare/data/models/stock_transaction_model.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/features/reports/period_filter.dart';
import 'package:motocare/features/reports/workshop_report_data.dart';
import 'package:motocare/utils/formatters.dart';
import 'package:motocare/features/reports/pdf_service.dart' show PdfOrientation;

class PdfWorkshopService {
  pw.Font? _notoSansRegular;
  pw.Font? _notoSansBold;
  bool _fontsLoaded = false;

  Future<void> _ensureFontsLoaded() async {
    if (_fontsLoaded) return;
    try {
      final regularBytes = await rootBundle.load(
        'assets/fonts/NotoSans-Regular.ttf',
      );
      final boldBytes = await rootBundle.load('assets/fonts/NotoSans-Bold.ttf');
      _notoSansRegular = pw.Font.ttf(regularBytes);
      _notoSansBold = pw.Font.ttf(boldBytes);
    } catch (_) {
      // Fallback ke Helvetica jika font tidak tersedia (test environment).
      _notoSansRegular = null;
      _notoSansBold = null;
    }
    _fontsLoaded = true;
  }

  PdfPageFormat _getPageFormat(PdfOrientation orientation) {
    return orientation == PdfOrientation.landscape
        ? PdfPageFormat.a4.landscape
        : PdfPageFormat.a4;
  }

  Future<Uint8List> generateWorkshopReport({
    required UserModel owner,
    required List<InventoryItem> items,
    required List<StockTransaction> transactions,
    DateTime? startDate,
    DateTime? endDate,
    PdfOrientation orientation = PdfOrientation.portrait,
  }) async {
    await _ensureFontsLoaded();
    final pageFormat = _getPageFormat(orientation);
    final doc = pw.Document(
      theme: pw.ThemeData.withFont(
        base: _notoSansRegular ?? pw.Font.helvetica(),
        bold: _notoSansBold ?? pw.Font.helveticaBold(),
      ),
    );
    final period = PeriodFilter(startDate: startDate, endDate: endDate);
    final filteredTransactions = transactions
        .where((tx) => period.contains(tx.transactionDate))
        .toList();

    final totalValue = items.fold(
      0,
      (sum, item) => sum + (item.stock * item.buyingPrice),
    );
    final totalSellingValue = items.fold(
      0,
      (sum, item) => sum + (item.stock * item.sellingPrice),
    );

    // Cover Page
    doc.addPage(
      pw.Page(
        pageFormat: pageFormat,
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.SizedBox(height: 40),
              _buildHeader(),
              pw.SizedBox(height: 40),
              pw.Text(
                'Laporan Analisis Bengkel MotoCare',
                style: pw.TextStyle(
                  fontSize: 24,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.blue900,
                ),
              ),
              pw.SizedBox(height: 30),
              _buildInfoCard(
                title: 'Informasi Pemilik',
                items: ['Pemilik: ${owner.fullName}'],
              ),
              pw.SizedBox(height: 20),
              _buildInfoCard(
                title: 'Periode Laporan',
                items: [
                  'Dari: ${startDate != null ? Formatters.formatDate(startDate.toIso8601String()) : "Awal"}',
                  'Sampai: ${endDate != null ? Formatters.formatDate(endDate.toIso8601String()) : "Sekarang"}',
                ],
              ),
              pw.SizedBox(height: 20),
              _buildInfoCard(
                title: 'Ringkasan',
                items: [
                  'Estimasi Nilai Inventaris: ${Formatters.formatCurrency(totalValue)}',
                  'Potensi Pendapatan: ${Formatters.formatCurrency(totalSellingValue)}',
                  'Potensi Profit: ${Formatters.formatCurrency(totalSellingValue - totalValue)}',
                ],
              ),
              pw.Spacer(),
              pw.Text(
                'Tanggal pembuatan laporan: ${Formatters.formatDate(DateTime.now().toIso8601String())}',
                style: const pw.TextStyle(
                  fontSize: 10,
                  color: PdfColors.grey600,
                ),
              ),
              pw.SizedBox(height: 20),
            ],
          );
        },
      ),
    );

    // Summary + Transaction Pages
    doc.addPage(
      pw.MultiPage(
        pageFormat: pageFormat,
        header: (pw.Context context) => _buildHeader(),
        build: (pw.Context context) {
          return [
            pw.SizedBox(height: 10),
            pw.Text(
              'Ringkasan Inventaris',
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 12),
            _buildInventorySummaryCard(totalValue, totalSellingValue),
            pw.SizedBox(height: 24),
            pw.Text(
              'Ringkasan Stok per Kategori',
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 12),
            _buildCategorySummary(items),
            pw.SizedBox(height: 24),
            pw.Text(
              'Status Inventaris',
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 12),
            _buildInventoryStatus(items),
          ];
        },
      ),
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: pageFormat,
        header: (pw.Context context) => _buildHeader(),
        build: (pw.Context context) {
          return [
            pw.SizedBox(height: 10),
            pw.Text(
              'Analisis Stok Menipis dan Stok Habis',
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 12),
            _buildLowStockAnalysis(items),
            pw.SizedBox(height: 24),
            pw.Text(
              'Riwayat Transaksi Stok Masuk dan Keluar',
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 12),
            if (filteredTransactions.isEmpty)
              pw.Center(
                child: pw.Padding(
                  padding: const pw.EdgeInsets.all(30),
                  child: pw.Text(
                    'Tidak ada transaksi pada periode ini.',
                    style: const pw.TextStyle(
                      fontSize: 14,
                      color: PdfColors.grey600,
                    ),
                  ),
                ),
              )
            else
              _buildStockTransactionsTable(filteredTransactions),
          ];
        },
      ),
    );

    return doc.save();
  }

  /// Generate laporan PDF langsung dari [WorkshopReportData] (periode inklusif,
  /// tanggal akhir ikut terhitung). Cocok untuk integrasi yang menggunakan
  /// WorkshopReportData bersama dengan Excel/Word.
  Future<Uint8List> generateWorkshopReportFromData({
    required UserModel owner,
    required WorkshopReportData data,
    String? vehicleName,
    String? licensePlate,
    String? reportTitle,
    PdfOrientation orientation = PdfOrientation.portrait,
  }) async {
    final startDate = data.period.startDate;
    final endDate = data.period.endDate;
    return generateWorkshopReport(
      owner: owner,
      items: data.items,
      transactions: data.transactions,
      startDate: startDate,
      endDate: endDate,
      orientation: orientation,
    );
  }

  pw.Widget _buildHeader() {
    return pw.Column(
      children: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.center,
          children: [
            pw.Container(
              width: 32,
              height: 32,
              decoration: pw.BoxDecoration(
                color: PdfColors.blue900,
                borderRadius: pw.BorderRadius.circular(6),
              ),
              alignment: pw.Alignment.center,
              child: pw.Text(
                'MC',
                style: pw.TextStyle(
                  color: PdfColors.white,
                  fontWeight: pw.FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ),
            pw.SizedBox(width: 8),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'MotoCare',
                  style: pw.TextStyle(
                    fontSize: 16,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.blue900,
                  ),
                ),
                pw.Text(
                  'Aplikasi Manajemen Servis Motor',
                  style: const pw.TextStyle(
                    fontSize: 8,
                    color: PdfColors.grey600,
                  ),
                ),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 8),
        pw.Divider(color: PdfColors.grey300, thickness: 1),
      ],
    );
  }

  pw.Widget _buildInfoCard({
    required String title,
    required List<String> items,
  }) {
    return pw.Container(
      width: double.infinity,
      margin: const pw.EdgeInsets.symmetric(horizontal: 40),
      padding: const pw.EdgeInsets.all(16),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey400),
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            title,
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 8),
          ...items.map(
            (item) => pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 4),
              child: pw.Text(item, style: const pw.TextStyle(fontSize: 11)),
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _buildInventorySummaryCard(int costValue, int sellValue) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(16),
      decoration: pw.BoxDecoration(
        color: PdfColors.grey100,
        border: pw.Border.all(color: PdfColors.grey400),
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            'Estimasi Nilai Inventaris',
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 8),
          pw.Text(
            Formatters.formatCurrency(costValue),
            style: pw.TextStyle(
              fontSize: 18,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.blue900,
            ),
          ),
          pw.SizedBox(height: 12),
          pw.Text(
            'Potensi Pendapatan: ${Formatters.formatCurrency(sellValue)}',
            style: const pw.TextStyle(fontSize: 12),
          ),
          pw.Text(
            'Potensi Profit: ${Formatters.formatCurrency(sellValue - costValue)}',
            style: const pw.TextStyle(fontSize: 12),
          ),
        ],
      ),
    );
  }

  pw.Widget _buildCategorySummary(List<InventoryItem> items) {
    final categories = <String, int>{};
    for (var item in items) {
      categories[item.category] = (categories[item.category] ?? 0) + item.stock;
    }

    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey400),
      columnWidths: {
        0: const pw.FlexColumnWidth(2.0),
        1: const pw.FlexColumnWidth(1.0),
      },
      children: [
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: PdfColors.grey200),
          children: [
            _buildTableCell('Kategori', isHeader: true),
            _buildTableCell(
              'Total Stok',
              isHeader: true,
              align: pw.TextAlign.right,
            ),
          ],
        ),
        ...categories.entries.map(
          (entry) => pw.TableRow(
            children: [
              _buildTableCell(entry.key),
              _buildTableCell(
                '${Formatters.formatNumber(entry.value)} unit',
                align: pw.TextAlign.right,
              ),
            ],
          ),
        ),
      ],
    );
  }

  pw.Widget _buildInventoryStatus(List<InventoryItem> items) {
    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey400),
      columnWidths: {
        0: const pw.FlexColumnWidth(2.0),
        1: const pw.FlexColumnWidth(1.0),
        2: const pw.FlexColumnWidth(1.0),
      },
      children: [
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: PdfColors.grey200),
          children: [
            _buildTableCell('Nama Barang', isHeader: true),
            _buildTableCell('Stok', isHeader: true, align: pw.TextAlign.right),
            _buildTableCell('Min', isHeader: true, align: pw.TextAlign.right),
          ],
        ),
        ...items.map(
          (item) => pw.TableRow(
            children: [
              _buildTableCell(item.itemName),
              _buildTableCell('${item.stock}', align: pw.TextAlign.right),
              _buildTableCell(
                '${item.minimumStock}',
                align: pw.TextAlign.right,
              ),
            ],
          ),
        ),
      ],
    );
  }

  pw.Widget _buildLowStockAnalysis(List<InventoryItem> items) {
    final outOfStock = items.where((i) => i.stock == 0).length;
    final lowStockItems = items
        .where((i) => i.stock <= i.minimumStock && i.stock > 0)
        .toList();

    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(16),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey400),
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            'Analisis Stok Menipis dan Stok Habis',
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 8),
          pw.Text(
            'Item dengan stok menipis atau habis: ${lowStockItems.length}',
            style: const pw.TextStyle(fontSize: 12),
          ),
          pw.Text(
            'Item stok habis: $outOfStock',
            style: const pw.TextStyle(fontSize: 12),
          ),
          if (lowStockItems.isNotEmpty) pw.SizedBox(height: 8),
          if (lowStockItems.isNotEmpty)
            ...lowStockItems.map(
              (item) => pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 4),
                child: pw.Text(
                  '${item.itemName} - Sisa: ${item.stock} | Min: ${item.minimumStock}',
                  style: const pw.TextStyle(fontSize: 11),
                ),
              ),
            ),
        ],
      ),
    );
  }

  pw.Widget _buildStockTransactionsTable(List<StockTransaction> transactions) {
    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey400),
      columnWidths: {
        0: const pw.FlexColumnWidth(1.5),
        1: const pw.FlexColumnWidth(1.0),
        2: const pw.FlexColumnWidth(1.0),
        3: const pw.FlexColumnWidth(2.0),
      },
      children: [
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: PdfColors.grey200),
          children: [
            _buildTableCell('Tanggal', isHeader: true),
            _buildTableCell(
              'Jenis',
              isHeader: true,
              align: pw.TextAlign.center,
            ),
            _buildTableCell(
              'Jumlah',
              isHeader: true,
              align: pw.TextAlign.right,
            ),
            _buildTableCell('Catatan', isHeader: true),
          ],
        ),
        ...transactions.map(
          (tx) => pw.TableRow(
            children: [
              _buildTableCell(Formatters.formatDate(tx.transactionDate)),
              _buildTableCell(
                tx.transactionType == 'IN' ? 'Masuk' : 'Keluar',
                align: pw.TextAlign.center,
              ),
              _buildTableCell(
                Formatters.formatNumber(tx.quantity),
                align: pw.TextAlign.right,
              ),
              _buildTableCell(tx.notes ?? '-'),
            ],
          ),
        ),
      ],
    );
  }

  static pw.Widget _buildTableCell(
    String text, {
    bool isHeader = false,
    pw.TextAlign align = pw.TextAlign.left,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.all(5),
      child: pw.Text(
        text,
        textAlign: align,
        style: pw.TextStyle(
          fontSize: isHeader ? 10 : 9,
          fontWeight: isHeader ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
    );
  }
}
