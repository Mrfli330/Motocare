import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:excel/excel.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/features/reports/workshop_report_data.dart';
import 'package:motocare/utils/formatters.dart';

/// Layanan ekspor laporan bengkel ke format Excel (.xlsx) yang asli.
///
/// File ini dipanggil oleh [WorkshopReportsScreen] untuk ketiga format
/// ekspor. Pola pembuatan worksheet (border, warna header, lebar kolom,
/// autofilter, freeze header) mengikuti [ExcelService] untuk laporan User
/// agar konsisten.
class ExcelWorkshopService {
  static const _headerBgHex = 'FF1E3A8A';
  static final CellStyle _headerStyle = CellStyle(
    bold: true,
    backgroundColorHex: ExcelColor.fromHexString(_headerBgHex),
    fontColorHex: ExcelColor.white,
    horizontalAlign: HorizontalAlign.Center,
  );

  static final CellStyle _totalRowStyle = CellStyle(
    bold: true,
    backgroundColorHex: ExcelColor.grey100,
  );

  static final CellStyle _currencyStyle = CellStyle(
    horizontalAlign: HorizontalAlign.Right,
  );

  /// Generate laporan bengkel XLSX dengan periode dan data identik.
  ///
  /// Sheet 1 "Ringkasan": meta laporan + ringkasan inventaris + stok
  /// masuk/keluar.
  /// Sheet 2 "Detail": semua transaksi pada periode.
  Uint8List generateWorkshopReport({
    required UserModel owner,
    required WorkshopReportData data,
    String? vehicleName,
    String? licensePlate,
    String? reportTitle,
    String? notes,
  }) {
    final excel = Excel.createExcel();
    _removeDefaultSheet(excel);

    // Sheet Meta
    final meta = excel['Meta'];
    final nowIso = DateTime.now().toIso8601String();
    meta.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0)).value =
        TextCellValue(reportTitle ?? 'Laporan Bengkel');
    meta.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 1)).value =
        TextCellValue('MotoCare - Laporan Bengkel');
    meta.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 2)).value =
        TextCellValue('Dibuat: ${Formatters.formatDate(nowIso)}');
    meta.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 3)).value =
        TextCellValue('Pemilik: ${owner.fullName}');
    meta
        .cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 4))
        .value = TextCellValue(
      'Kendaraan: ${vehicleName ?? 'Tidak ada data'} | No. Polisi: ${licensePlate ?? 'Tidak ada data'}',
    );
    meta.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 5)).value =
        TextCellValue('Periode: ${data.period.label(Formatters.formatDate)}');
    if (notes != null && notes.isNotEmpty) {
      meta.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 6)).value =
          TextCellValue(notes);
    }

    // Sheet Ringkasan
    final summary = excel['Ringkasan'];
    _writeTable(
      summary,
      headers: ['Metrik', 'Nilai'],
      rows: [
        [TextCellValue('Total Barang'), IntCellValue(data.items.length)],
        [TextCellValue('Total Stok'), IntCellValue(data.totalQuantity)],
        [
          TextCellValue('Nilai Inventaris (Beli)'),
          IntCellValue(data.inventoryCostValue),
        ],
        [
          TextCellValue('Potensi Pendapatan (Jual)'),
          IntCellValue(data.inventorySellValue),
        ],
        [
          TextCellValue('Potensi Profit'),
          IntCellValue(data.inventorySellValue - data.inventoryCostValue),
        ],
        [TextCellValue('Stok Masuk'), IntCellValue(data.incomingQuantity)],
        [TextCellValue('Stok Keluar'), IntCellValue(data.outgoingQuantity)],
        [
          TextCellValue('Total Transaksi Periode'),
          IntCellValue(data.transactions.length),
        ],
        [
          TextCellValue('Barang Stok Menipis'),
          IntCellValue(data.lowStockItems.length),
        ],
        [
          TextCellValue('Barang Stok Habis'),
          IntCellValue(data.outOfStockCount),
        ],
      ],
      columnWidths: {0: 35, 1: 20},
    );

    // Sheet Detail Stok Masuk & Keluar
    final detail = excel['Detail Stok'];
    final transactions = data.transactions;
    final rows = <List<CellValue>>[];
    if (transactions.isEmpty) {
      rows.add([TextCellValue('Tidak ada transaksi pada periode ini')]);
    } else {
      for (var i = 0; i < transactions.length; i++) {
        final t = transactions[i];
        final isIn = t.transactionType == 'IN';
        rows.add([
          IntCellValue(i + 1),
          TextCellValue(Formatters.formatDate(t.transactionDate)),
          TextCellValue(isIn ? 'Masuk' : 'Keluar'),
          IntCellValue(isIn ? t.quantity : 0),
          IntCellValue(isIn ? 0 : t.quantity),
          TextCellValue(t.notes ?? '-'),
        ]);
      }
      rows.add([
        TextCellValue(''),
        TextCellValue('TOTAL'),
        TextCellValue('${transactions.length} transaksi'),
        IntCellValue(data.incomingQuantity),
        IntCellValue(data.outgoingQuantity),
        TextCellValue(''),
      ]);
    }
    _writeTable(
      detail,
      headers: ['No', 'Tanggal', 'Jenis', 'Masuk', 'Keluar', 'Catatan'],
      rows: rows,
      columnWidths: {0: 5, 1: 18, 2: 10, 3: 10, 4: 10, 5: 30},
    );

    // Sheet Daftar Barang
    final itemSheet = excel['Daftar Barang'];
    final itemRows = <List<CellValue>>[];
    if (data.items.isEmpty) {
      itemRows.add([TextCellValue('Tidak ada data inventaris')]);
    } else {
      for (var i = 0; i < data.items.length; i++) {
        final it = data.items[i];
        itemRows.add([
          IntCellValue(i + 1),
          TextCellValue(it.itemName),
          TextCellValue(it.category),
          TextCellValue(it.itemCode),
          IntCellValue(it.stock),
          IntCellValue(it.minimumStock),
          IntCellValue(it.buyingPrice),
          IntCellValue(it.sellingPrice),
          TextCellValue(it.stock <= it.minimumStock ? 'Menipis' : 'Aman'),
        ]);
      }
    }
    _writeTable(
      itemSheet,
      headers: [
        'No',
        'Nama Barang',
        'Kategori',
        'Kode Barang',
        'Stok',
        'Min Stok',
        'Harga Beli',
        'Harga Jual',
        'Status',
      ],
      rows: itemRows,
      columnWidths: {
        0: 5,
        1: 30,
        2: 20,
        3: 18,
        4: 8,
        5: 10,
        6: 12,
        7: 12,
        8: 10,
      },
    );

    _finalizeSheets(excel, 'Ringkasan');

    final encoded = excel.encode()!;
    return _postProcessXlsx(
      Uint8List.fromList(encoded),
      sheetColumnCounts: {'Ringkasan': 2, 'Detail Stok': 6, 'Daftar Barang': 9},
    );
  }

  void _removeDefaultSheet(Excel excel) {
    final defaultName = excel.getDefaultSheet();
    if (defaultName != null) {
      const reportSheets = {
        'Meta',
        'Ringkasan',
        'Detail Stok',
        'Daftar Barang',
      };
      if (!reportSheets.contains(defaultName)) {
        excel.delete(defaultName);
      }
    }
  }

  void _finalizeSheets(Excel excel, String activeSheet) {
    final defaultName = excel.getDefaultSheet();
    if (defaultName != null &&
        defaultName != activeSheet &&
        excel.sheets.containsKey(defaultName)) {
      const reportSheets = {
        'Meta',
        'Ringkasan',
        'Detail Stok',
        'Daftar Barang',
      };
      if (!reportSheets.contains(defaultName)) {
        excel.delete(defaultName);
      }
    }
    excel.setDefaultSheet(activeSheet);
  }

  void _writeTable(
    Sheet sheet, {
    required List<String> headers,
    required List<List<CellValue>> rows,
    Map<int, double>? columnWidths,
  }) {
    for (var i = 0; i < headers.length; i++) {
      final cell = sheet.cell(
        CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0),
      );
      cell.value = TextCellValue(headers[i]);
      cell.cellStyle = _headerStyle;
    }
    if (columnWidths != null) {
      columnWidths.forEach((col, width) {
        sheet.setColumnWidth(col, width);
      });
    }
    for (var r = 0; r < rows.length; r++) {
      for (var c = 0; c < rows[r].length; c++) {
        final cell = sheet.cell(
          CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r + 1),
        );
        cell.value = rows[r][c];
        if (r == rows.length - 1) {
          cell.cellStyle = _totalRowStyle;
        } else if (c >= 3 && c <= 5) {
          cell.cellStyle = _currencyStyle;
        }
      }
    }
  }

  Uint8List _postProcessXlsx(
    Uint8List bytes, {
    required Map<String, int> sheetColumnCounts,
  }) {
    final archive = ZipDecoder().decodeBytes(bytes);
    final files = List<ArchiveFile>.of(archive.files);
    final sheetFileNameBySheetName = <String, String>{};
    _buildSheetNameMap(files, sheetFileNameBySheetName);
    for (final entry in sheetColumnCounts.entries) {
      final fname = sheetFileNameBySheetName[entry.key];
      if (fname == null) continue;
      final idx = files.indexWhere((f) => f.name == fname);
      if (idx < 0) continue;
      var xml = utf8.decode(files[idx].content as List<int>);
      xml = _injectAutoFilter(xml, entry.value);
      xml = _injectFreezePane(xml);
      final newContent = utf8.encode(xml);
      files[idx] = ArchiveFile(fname, newContent.length, newContent);
    }
    final outArchive = Archive();
    for (final f in files) {
      outArchive.addFile(f);
    }
    final out = ZipEncoder().encode(outArchive);
    if (out == null) return bytes;
    return Uint8List.fromList(out);
  }

  void _buildSheetNameMap(List<ArchiveFile> files, Map<String, String> out) {
    ArchiveFile? workbookFile;
    ArchiveFile? relsFile;
    for (final f in files) {
      if (f.name == 'xl/workbook.xml') workbookFile = f;
      if (f.name == 'xl/_rels/workbook.xml.rels') relsFile = f;
    }
    if (workbookFile == null || relsFile == null) return;
    final workbookXml = utf8.decode(workbookFile.content as List<int>);
    final relsXml = utf8.decode(relsFile.content as List<int>);
    final relIdToTarget = <String, String>{};
    for (final m in RegExp(
      r'<Relationship[^>]*Id="([^"]+)"[^>]*Target="([^"]+)"',
    ).allMatches(relsXml)) {
      relIdToTarget[m.group(1)!] = m.group(2)!;
    }
    for (final m in RegExp(
      r'<sheet[^>]*name="([^"]+)"[^>]*r:id="([^"]+)"',
    ).allMatches(workbookXml)) {
      final name = m.group(1)!;
      final rid = m.group(2)!;
      final target = relIdToTarget[rid];
      if (target != null) {
        final path = target.startsWith('/')
            ? target.substring(1)
            : (target.startsWith('xl/') ? target : 'xl/$target');
        out[name] = path;
      }
    }
  }

  String _injectAutoFilter(String xml, int numColumns) {
    if (xml.contains('<autoFilter')) return xml;
    final lastRowMatch = RegExp(r'<row r="(\d+)"').allMatches(xml).toList();
    int lastRow = 1;
    if (lastRowMatch.isNotEmpty) {
      lastRow = int.parse(lastRowMatch.last.group(1)!);
    }
    final lastCol = _columnIndexToLetter(numColumns - 1);
    final ref = 'A1:$lastCol$lastRow';
    final autoFilterTag = '<autoFilter ref="$ref"/>';
    final insertPos = xml.lastIndexOf('</worksheet>');
    if (insertPos > 0) {
      return xml.substring(0, insertPos) +
          autoFilterTag +
          xml.substring(insertPos);
    }
    return xml;
  }

  String _injectFreezePane(String xml) {
    if (xml.contains('<pane ')) return xml;
    final paneTag =
        '<pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/>';
    final m1 = RegExp(r'(<sheetView[^>]*>)').firstMatch(xml);
    if (m1 != null) {
      final idx = m1.end;
      return xml.substring(0, idx) + paneTag + xml.substring(idx);
    }
    if (xml.contains('<sheetView/>')) {
      return xml.replaceAll('<sheetView/>', '<sheetView>$paneTag</sheetView>');
    }
    return xml;
  }

  static String _columnIndexToLetter(int index) {
    if (index < 26) {
      return String.fromCharCode(65 + index);
    }
    final letter1 = String.fromCharCode(64 + index ~/ 26);
    final letter2 = String.fromCharCode(65 + index % 26);
    return '$letter1$letter2';
  }
}
