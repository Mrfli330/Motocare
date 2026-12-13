import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:motocare/core/constants/service_types.dart';
import 'package:motocare/data/models/maintenance_record_model.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/logic/maintenance_calculator.dart';
import 'package:motocare/utils/formatters.dart';

enum PdfOrientation { portrait, landscape }

class PdfService {
  /// Font Unicode (Noto Sans) untuk mendukung karakter Indonesia dan khusus.
  /// Di-load dari asset dan di-embed ke setiap PDF yang dihasilkan.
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
      // Di test environment atau jika asset tidak tersedia, fallback ke font
      // default (Helvetica) agar PDF tetap bisa dibuat. Karakter non-ASCII
      // mungkin tidak render, tapi tidak ada error/overflow.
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

  /// Generate service history report PDF
  Future<Uint8List> generateServiceHistoryReport({
    required UserModel user,
    required List<MaintenanceRecord> records,
    String? vehicleName,
    String? licensePlate,
    DateTime? startDate,
    DateTime? endDate,
    PdfOrientation orientation = PdfOrientation.portrait,
  }) async {
    await _ensureFontsLoaded(); // Load font Unicode
    final doc = pw.Document(
      theme: pw.ThemeData.withFont(
        base: _notoSansRegular ?? pw.Font.helvetica(),
        bold: _notoSansBold ?? pw.Font.helveticaBold(),
      ),
    );
    final pageFormat = _getPageFormat(orientation);
    final filteredRecords = _filterByDate(records, startDate, endDate);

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
                'Laporan Riwayat Servis',
                style: pw.TextStyle(
                  fontSize: 24,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.blue900,
                ),
              ),
              pw.SizedBox(height: 30),
              _buildInfoCard(
                title: 'Informasi Kendaraan',
                items: [
                  'Nama Kendaraan: ${vehicleName ?? 'Tidak ada data'}',
                  'No. Polisi: ${licensePlate ?? 'Tidak ada data'}',
                  'Pemilik: ${user.fullName}',
                ],
              ),
              pw.SizedBox(height: 20),
              _buildInfoCard(
                title: 'Periode Laporan',
                items: [
                  'Dari: ${startDate != null ? Formatters.formatDate(startDate.toIso8601String()) : 'Semua Waktu'}',
                  'Sampai: ${endDate != null ? Formatters.formatDate(endDate.toIso8601String()) : 'Sekarang'}',
                ],
              ),
              pw.SizedBox(height: 20),
              _buildInfoCard(
                title: 'Ringkasan',
                items: [
                  'Jumlah Catatan Servis: ${filteredRecords.length}',
                  if (filteredRecords.isNotEmpty)
                    'Total Biaya: ${Formatters.formatCurrency(_calculateTotal(filteredRecords))}',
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

    // Table Content Page (MultiPage handles multi-page tables automatically)
    doc.addPage(
      pw.MultiPage(
        pageFormat: pageFormat,
        header: (pw.Context context) => _buildHeader(),
        footer: (pw.Context context) => _buildFooter(context),
        build: (pw.Context context) {
          return [
            pw.SizedBox(height: 10),
            pw.Text(
              'Riwayat Servis',
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 6),
            pw.Text(
              'Kendaraan: ${vehicleName ?? 'Tidak ada data'} | No. Polisi: ${licensePlate ?? 'Tidak ada data'}',
              style: const pw.TextStyle(fontSize: 10),
            ),
            pw.Text(
              'Periode: ${startDate != null ? Formatters.formatDate(startDate.toIso8601String()) : 'Semua Waktu'} s/d ${endDate != null ? Formatters.formatDate(endDate.toIso8601String()) : 'Sekarang'}',
              style: const pw.TextStyle(fontSize: 10),
            ),
            pw.SizedBox(height: 16),
            if (filteredRecords.isEmpty)
              pw.Center(
                child: pw.Padding(
                  padding: const pw.EdgeInsets.all(30),
                  child: pw.Text(
                    'Tidak ada data catatan servis untuk periode ini.',
                    style: const pw.TextStyle(
                      fontSize: 14,
                      color: PdfColors.grey600,
                    ),
                  ),
                ),
              )
            else
              _buildServiceHistoryTableContent(filteredRecords),
          ];
        },
      ),
    );

    return doc.save();
  }

  /// Generate expense report PDF
  Future<Uint8List> generateExpenseReport({
    required UserModel user,
    required List<MaintenanceRecord> records,
    String? vehicleName,
    String? licensePlate,
    DateTime? startDate,
    DateTime? endDate,
    PdfOrientation orientation = PdfOrientation.portrait,
  }) async {
    await _ensureFontsLoaded(); // Load font Unicode
    final doc = pw.Document(
      theme: pw.ThemeData.withFont(
        base: _notoSansRegular ?? pw.Font.helvetica(),
        bold: _notoSansBold ?? pw.Font.helveticaBold(),
      ),
    );
    final pageFormat = _getPageFormat(orientation);
    final filteredRecords = _filterByDate(records, startDate, endDate);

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
                'Laporan Pengeluaran',
                style: pw.TextStyle(
                  fontSize: 24,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.blue900,
                ),
              ),
              pw.SizedBox(height: 30),
              _buildInfoCard(
                title: 'Informasi Kendaraan',
                items: [
                  'Nama Kendaraan: ${vehicleName ?? 'Tidak ada data'}',
                  'No. Polisi: ${licensePlate ?? 'Tidak ada data'}',
                  'Pemilik: ${user.fullName}',
                ],
              ),
              pw.SizedBox(height: 20),
              _buildInfoCard(
                title: 'Periode Laporan',
                items: [
                  'Dari: ${startDate != null ? Formatters.formatDate(startDate.toIso8601String()) : 'Semua Waktu'}',
                  'Sampai: ${endDate != null ? Formatters.formatDate(endDate.toIso8601String()) : 'Sekarang'}',
                ],
              ),
              pw.SizedBox(height: 20),
              _buildInfoCard(
                title: 'Ringkasan Pengeluaran',
                items: [
                  'Jumlah Catatan: ${filteredRecords.length}',
                  'Total Pengeluaran: ${Formatters.formatCurrency(_calculateTotal(filteredRecords))}',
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

    // Expense Content Pages (Summary + Breakdown)
    final grouped = MaintenanceCalculator.groupByServiceType(filteredRecords);

    doc.addPage(
      pw.MultiPage(
        pageFormat: pageFormat,
        header: (pw.Context context) => _buildHeader(),
        footer: (pw.Context context) => _buildFooter(context),
        build: (pw.Context context) {
          return [
            pw.SizedBox(height: 10),
            pw.Text(
              'Ringkasan Pengeluaran per Jenis Servis',
              style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 6),
            pw.Text(
              'Kendaraan: ${vehicleName ?? 'Tidak ada data'} | No. Polisi: ${licensePlate ?? 'Tidak ada data'}',
              style: const pw.TextStyle(fontSize: 10),
            ),
            pw.SizedBox(height: 12),
            if (grouped.isEmpty)
              pw.Center(
                child: pw.Padding(
                  padding: const pw.EdgeInsets.all(20),
                  child: pw.Text(
                    'Tidak ada data pengeluaran.',
                    style: const pw.TextStyle(color: PdfColors.grey600),
                  ),
                ),
              )
            else
              _buildExpenseSummaryTable(grouped, filteredRecords),
            pw.SizedBox(height: 24),
            pw.Text(
              'Rincian Pengeluaran',
              style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 12),
            if (filteredRecords.isEmpty)
              pw.Center(
                child: pw.Padding(
                  padding: const pw.EdgeInsets.all(20),
                  child: pw.Text(
                    'Tidak ada rincian pengeluaran.',
                    style: const pw.TextStyle(color: PdfColors.grey600),
                  ),
                ),
              )
            else
              _buildExpenseBreakdownTable(filteredRecords),
          ];
        },
      ),
    );

    return doc.save();
  }

  /// Filter records by date range (inclusive)
  List<MaintenanceRecord> _filterByDate(
    List<MaintenanceRecord> records,
    DateTime? startDate,
    DateTime? endDate,
  ) {
    if (startDate == null && endDate == null) return records;

    return records.where((record) {
      final recordDate = DateTime.tryParse(record.serviceDate);
      if (recordDate == null) return true;

      if (startDate != null && endDate != null) {
        return !recordDate.isBefore(startDate) && !recordDate.isAfter(endDate);
      }
      if (startDate != null) {
        return !recordDate.isBefore(startDate);
      }
      if (endDate != null) {
        return !recordDate.isAfter(endDate);
      }
      return true;
    }).toList();
  }

  /// Helper to build structured info cards on cover pages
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

  /// Service history table builder
  pw.Widget _buildServiceHistoryTableContent(List<MaintenanceRecord> records) {
    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey400),
      columnWidths: {
        0: const pw.FixedColumnWidth(25),
        1: const pw.FlexColumnWidth(1.2),
        2: const pw.FlexColumnWidth(1.2),
        3: const pw.FlexColumnWidth(1.0),
        4: const pw.FlexColumnWidth(1.2),
        5: const pw.FlexColumnWidth(1.5),
      },
      children: [
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: PdfColors.grey200),
          children: [
            _buildTableCell('No', isHeader: true),
            _buildTableCell('Tanggal', isHeader: true),
            _buildTableCell('Jenis Servis', isHeader: true),
            _buildTableCell('Odometer', isHeader: true),
            _buildTableCell('Biaya', isHeader: true),
            _buildTableCell('Keterangan', isHeader: true),
          ],
        ),
        ...records.asMap().entries.map((entry) {
          final idx = entry.key + 1;
          final r = entry.value;
          return pw.TableRow(
            children: [
              _buildTableCell('$idx', align: pw.TextAlign.center),
              _buildTableCell(
                Formatters.formatDate(r.serviceDate),
                align: pw.TextAlign.center,
              ),
              _buildTableCell(ServiceTypes.canonical(r.serviceType)),
              _buildTableCell(
                r.odometer > 0
                    ? '${Formatters.formatNumber(r.odometer)} km'
                    : '-',
                align: pw.TextAlign.right,
              ),
              _buildTableCell(
                Formatters.formatCurrency(r.cost),
                align: pw.TextAlign.right,
              ),
              _buildTableCell(r.notes ?? '-'),
            ],
          );
        }),
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: PdfColors.grey200),
          children: [
            _buildTableCell(''),
            _buildTableCell(
              'Total',
              isHeader: true,
              align: pw.TextAlign.center,
            ),
            _buildTableCell(''),
            _buildTableCell(''),
            _buildTableCell(
              Formatters.formatCurrency(_calculateTotal(records)),
              isHeader: true,
              align: pw.TextAlign.right,
            ),
            _buildTableCell(''),
          ],
        ),
      ],
    );
  }

  /// Expense summary table builder
  pw.Widget _buildExpenseSummaryTable(
    Map<String, int> grouped,
    List<MaintenanceRecord> records,
  ) {
    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey400),
      columnWidths: {
        0: const pw.FlexColumnWidth(2.0),
        1: const pw.FlexColumnWidth(1.0),
        2: const pw.FlexColumnWidth(1.5),
      },
      children: [
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: PdfColors.grey200),
          children: [
            _buildTableCell('Jenis Servis', isHeader: true),
            _buildTableCell(
              'Jumlah',
              isHeader: true,
              align: pw.TextAlign.center,
            ),
            _buildTableCell(
              'Total Biaya',
              isHeader: true,
              align: pw.TextAlign.right,
            ),
          ],
        ),
        ...grouped.entries.map((entry) {
          final count = records
              .where((r) => ServiceTypes.canonical(r.serviceType) == entry.key)
              .length;
          return pw.TableRow(
            children: [
              _buildTableCell(entry.key),
              _buildTableCell('$count kali', align: pw.TextAlign.center),
              _buildTableCell(
                Formatters.formatCurrency(entry.value),
                align: pw.TextAlign.right,
              ),
            ],
          );
        }),
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: PdfColors.grey200),
          children: [
            _buildTableCell('TOTAL', isHeader: true),
            _buildTableCell(
              '${records.length} kali',
              isHeader: true,
              align: pw.TextAlign.center,
            ),
            _buildTableCell(
              Formatters.formatCurrency(_calculateTotal(records)),
              isHeader: true,
              align: pw.TextAlign.right,
            ),
          ],
        ),
      ],
    );
  }

  /// Expense breakdown table builder
  pw.Widget _buildExpenseBreakdownTable(List<MaintenanceRecord> records) {
    return _buildServiceHistoryTableContent(records);
  }

  /// Helper for building table cell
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

  /// Build MotoCare header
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

  /// Build footer with page number
  pw.Widget _buildFooter(pw.Context context) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 10),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'MotoCare - Dokumen Laporan Resmi',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
          ),
          pw.Text(
            'Halaman ${context.pageNumber} dari ${context.pagesCount}',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
          ),
        ],
      ),
    );
  }

  /// Calculate total cost from records
  int _calculateTotal(List<MaintenanceRecord> records) {
    return records.fold(0, (sum, r) => sum + r.cost);
  }
}
