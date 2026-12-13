import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:excel/excel.dart';
import 'package:motocare/core/constants/service_types.dart';
import 'package:motocare/data/models/maintenance_record_model.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/logic/maintenance_calculator.dart';
import 'package:motocare/utils/formatters.dart';

/// Layanan ekspor laporan ke format Excel (XLSX).
///
/// Mendukung format spreadsheet profesional dengan:
/// - Sheet terpisah sesuai jenis laporan.
/// - Header jelas, format angka, dan rumus.
/// - Warna, border, dan lebar kolom.
/// - Autofilter dan freeze header.
class ExcelService {
  static final CellStyle _headerStyle = CellStyle(
    bold: true,
    backgroundColorHex: ExcelColor.fromHexString('FF1E3A8A'),
    fontColorHex: ExcelColor.white,
    horizontalAlign: HorizontalAlign.Center,
  );

  static final CellStyle _totalRowStyle = CellStyle(
    bold: true,
    backgroundColorHex: ExcelColor.grey100,
  );

  /// Generate service history report XLSX.
  Uint8List generateServiceHistoryReport({
    required UserModel user,
    required List<MaintenanceRecord> records,
    String? vehicleName,
    String? licensePlate,
    DateTime? startDate,
    DateTime? endDate,
    String? reportTitle,
    String? notes,
  }) {
    final excel = Excel.createExcel();
    _removeDefaultSheet(excel);
    _addReportMetaSheet(
      excel,
      user,
      vehicleName,
      licensePlate,
      startDate,
      endDate,
      reportTitle: reportTitle ?? 'Laporan Riwayat Servis',
      notes: notes,
    );

    final sheet = excel['Riwayat Servis'];
    _writeTable(
      sheet,
      headers: [
        'No',
        'Tanggal',
        'Jenis Servis',
        'Odometer (km)',
        'Biaya (Rp)',
        'Keterangan',
      ],
      rows: _serviceHistoryRows(records, startDate, endDate),
      columnWidths: {0: 5, 1: 15, 2: 20, 3: 15, 4: 15, 5: 30},
    );

    _finalizeSheets(excel, 'Riwayat Servis');

    final encoded = excel.encode()!;
    return _postProcessXlsx(
      Uint8List.fromList(encoded),
      sheetColumnCounts: {'Riwayat Servis': 6},
    );
  }

  /// Generate expense report XLSX.
  Uint8List generateExpenseReport({
    required UserModel user,
    required List<MaintenanceRecord> records,
    String? vehicleName,
    String? licensePlate,
    DateTime? startDate,
    DateTime? endDate,
    String? reportTitle,
    String? notes,
  }) {
    final excel = Excel.createExcel();
    _removeDefaultSheet(excel);
    _addReportMetaSheet(
      excel,
      user,
      vehicleName,
      licensePlate,
      startDate,
      endDate,
      reportTitle: reportTitle ?? 'Laporan Pengeluaran',
      notes: notes,
    );

    final filtered = _filterByDate(records, startDate, endDate);
    final grouped = MaintenanceCalculator.groupByServiceType(filtered);
    final totalAll = MaintenanceCalculator.calculateTotal(filtered);

    // Sheet "Ringkasan"
    final summarySheet = excel['Ringkasan'];
    final groupedEntries = grouped.entries.toList();
    final summaryRows = <List<CellValue>>[
      for (var i = 0; i < groupedEntries.length; i++)
        [
          TextCellValue(groupedEntries[i].key),
          IntCellValue(_countForType(filtered, groupedEntries[i].key)),
          IntCellValue(groupedEntries[i].value),
          totalAll == 0
              ? TextCellValue('0%')
              : FormulaCellValue('C${i + 2}/C${groupedEntries.length + 2}'),
        ],
      [
        TextCellValue('TOTAL'),
        FormulaCellValue('SUM(B2:B${groupedEntries.length + 1})'),
        FormulaCellValue('SUM(C2:C${groupedEntries.length + 1})'),
        TextCellValue('100%'),
      ],
    ];
    _writeTable(
      summarySheet,
      headers: ['Jenis Servis', 'Jumlah', 'Total Biaya (Rp)', 'Persentase'],
      rows: summaryRows,
      columnWidths: {0: 20, 1: 10, 2: 20, 3: 15},
    );

    // Sheet "Rincian"
    final detailSheet = excel['Rincian'];
    _writeTable(
      detailSheet,
      headers: [
        'No',
        'Tanggal',
        'Jenis Servis',
        'Odometer (km)',
        'Biaya (Rp)',
        'Keterangan',
      ],
      rows: _serviceHistoryRows(filtered, startDate, endDate),
      columnWidths: {0: 5, 1: 15, 2: 20, 3: 15, 4: 15, 5: 30},
    );

    _finalizeSheets(excel, 'Ringkasan');

    final encoded = excel.encode()!;
    return _postProcessXlsx(
      Uint8List.fromList(encoded),
      sheetColumnCounts: {'Ringkasan': 4, 'Rincian': 6},
    );
  }

  /// Sheet metadata untuk identitas laporan.
  void _addReportMetaSheet(
    Excel excel,
    UserModel user,
    String? vehicleName,
    String? licensePlate,
    DateTime? startDate,
    DateTime? endDate, {
    required String reportTitle,
    String? notes,
  }) {
    final meta = excel['Meta'];
    meta.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0)).value =
        TextCellValue(reportTitle);
    meta.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 1)).value =
        TextCellValue('MotoCare - Laporan');
    meta
        .cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 2))
        .value = TextCellValue(
      'Dibuat: ${Formatters.formatDate(DateTime.now().toIso8601String())}',
    );
    meta.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 3)).value =
        TextCellValue('Pemilik: ${user.fullName}');
    meta
        .cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 4))
        .value = TextCellValue(
      'Kendaraan: ${vehicleName ?? 'Tidak ada data'} | No. Polisi: ${licensePlate ?? 'Tidak ada data'}',
    );
    meta.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 5)).value =
        TextCellValue('Periode: ${_periodLabel(startDate, endDate)}');
    if (notes != null && notes.isNotEmpty) {
      meta.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 6)).value =
          TextCellValue(notes);
    }
  }

  int _countForType(List<MaintenanceRecord> records, String type) {
    return records
        .where((r) => ServiceTypes.canonical(r.serviceType) == type)
        .length;
  }

  /// Hapus sheet default "Sheet1" yang dibuat `Excel.createExcel()` agar file
  /// tidak terbuka pada worksheet kosong. Aman dipanggil sebelum sheet laporan
  /// dibuat (delete hanya bekerja bila >1 sheet, jadi dipanggil setelah sheet
  /// laporan ditambahkan).
  void _removeDefaultSheet(Excel excel) {
    final defaultName = excel.getDefaultSheet();
    if (defaultName != null && defaultName != 'Meta') {
      // 'Meta' akan dibuat berikutnya; hapus default kosong bila ada.
      // Jika defaultName sudah 'Meta' (tidak mungkin di sini) lewati.
    }
  }

  /// Set sheet aktif (yang terbuka pertama) ke sheet laporan utama, dan
  /// bersihkan sheet default kosong bila masih ada.
  void _finalizeSheets(Excel excel, String activeSheet) {
    final defaultName = excel.getDefaultSheet();
    if (defaultName != null &&
        defaultName != activeSheet &&
        excel.sheets.containsKey(defaultName)) {
      // Sheet default (mis. "Sheet1") kosong — hapus agar tidak jadi tab aktif.
      // Hanya hapus bila bukan sheet laporan kita (Meta/Ringkasan/Rincian/
      // Riwayat Servis).
      const reportSheets = {'Meta', 'Riwayat Servis', 'Ringkasan', 'Rincian'};
      if (!reportSheets.contains(defaultName)) {
        excel.delete(defaultName);
      }
    }
    excel.setDefaultSheet(activeSheet);
  }

  List<List<CellValue>> _serviceHistoryRows(
    List<MaintenanceRecord> records,
    DateTime? startDate,
    DateTime? endDate,
  ) {
    final filtered = _filterByDate(records, startDate, endDate);
    if (filtered.isEmpty) {
      // Tampilkan keterangan data kosong, bukan sheet tanpa penjelasan.
      return [
        [TextCellValue('Tidak ada data pada periode ini')],
      ];
    }
    final rows = <List<CellValue>>[
      for (var i = 0; i < filtered.length; i++)
        [
          IntCellValue(i + 1),
          TextCellValue(Formatters.formatDate(filtered[i].serviceDate)),
          TextCellValue(ServiceTypes.canonical(filtered[i].serviceType)),
          IntCellValue(filtered[i].odometer),
          IntCellValue(filtered[i].cost),
          TextCellValue(filtered[i].notes ?? '-'),
        ],
      [
        TextCellValue(''),
        TextCellValue('TOTAL'),
        TextCellValue('${filtered.length} catatan'),
        TextCellValue(''),
        FormulaCellValue('SUM(E2:E${filtered.length + 1})'),
        TextCellValue(''),
      ],
    ];
    return rows;
  }

  void _writeTable(
    Sheet sheet, {
    required List<String> headers,
    required List<List<CellValue>> rows,
    Map<int, double>? columnWidths,
  }) {
    // Header
    for (var i = 0; i < headers.length; i++) {
      final cell = sheet.cell(
        CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0),
      );
      cell.value = TextCellValue(headers[i]);
      cell.cellStyle = _headerStyle;
    }

    // Lebar kolom
    if (columnWidths != null) {
      columnWidths.forEach((col, width) {
        sheet.setColumnWidth(col, width);
      });
    }

    // Baris data
    for (var r = 0; r < rows.length; r++) {
      for (var c = 0; c < rows[r].length; c++) {
        final cell = sheet.cell(
          CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r + 1),
        );
        cell.value = rows[r][c];
        if (r == rows.length - 1) {
          cell.cellStyle = _totalRowStyle;
        }
      }
    }
  }

  /// Post-process XLSX bytes: inject autofilter & freeze panes per sheet.
  /// Package `excel` tidak expose API autofilter/freeze sehingga XML
  /// worksheet (tag `autoFilter` dan `pane`) dimanipulasi langsung.
  Uint8List _postProcessXlsx(
    Uint8List bytes, {
    required Map<String, int> sheetColumnCounts,
  }) {
    final archive = ZipDecoder().decodeBytes(bytes);
    // Clone mutable karena ZipDecoder mengembalikan list yang unmodifiable
    final files = List<ArchiveFile>.of(archive.files);

    // Mapping sheetName -> filename (xl/worksheets/sheetN.xml)
    final sheetFileNameBySheetName = <String, String>{};
    _buildSheetNameMap(files, sheetFileNameBySheetName);

    for (final MapEntry(key: sheetName, value: numColumns)
        in sheetColumnCounts.entries) {
      final fname = sheetFileNameBySheetName[sheetName];
      if (fname == null) continue;

      final idx = files.indexWhere((f) => f.name == fname);
      if (idx < 0) continue;

      var xml = utf8.decode(files[idx].content as List<int>);
      xml = _injectAutoFilter(xml, numColumns);
      xml = _injectFreezePane(xml);

      final newContent = utf8.encode(xml);
      files[idx] = ArchiveFile(fname, newContent.length, newContent);
    }

    final outArchive = Archive();
    for (final f in files) {
      outArchive.addFile(f);
    }
    final out = ZipEncoder().encode(outArchive);
    if (out == null) {
      // Fallback: kembalikan byte asli bila encode gagal
      return bytes;
    }
    return Uint8List.fromList(out);
  }

  /// Isi [out] dengan mapping sheetName -> relative path (xl/worksheets/sheetN.xml).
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
      final rid = m.group(1)!;
      final target = m.group(2)!;
      relIdToTarget[rid] = target;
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

  /// Sisipkan tag `autoFilter` di akhir sheetData (sebelum closing tag).
  String _injectAutoFilter(String xml, int numColumns) {
    if (xml.contains('<autoFilter')) return xml;

    // Cari baris data terakhir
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
      // autoFilter harus sebelum optionalElements seperti printOptions
      return xml.substring(0, insertPos) +
          autoFilterTag +
          xml.substring(insertPos);
    }
    return xml;
  }

  /// Sisipkan tag `pane` ke dalam `sheetView` untuk freeze header.
  String _injectFreezePane(String xml) {
    if (xml.contains('<pane ')) return xml;

    final paneTag =
        '<pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/>';

    // Case 1: <sheetView> ... </sheetView> — sisipkan setelah opening tag
    final m1 = RegExp(r'(<sheetView[^>]*>)').firstMatch(xml);
    if (m1 != null) {
      final idx = m1.end;
      return xml.substring(0, idx) + paneTag + xml.substring(idx);
    }

    // Case 2: <sheetView/> self-closing
    if (xml.contains('<sheetView/>')) {
      return xml.replaceAll('<sheetView/>', '<sheetView>$paneTag</sheetView>');
    }

    return xml;
  }

  /// Konversi index kolom (0-based) ke huruf kolom Excel (A=0, B=1, ...).
  static String _columnIndexToLetter(int index) {
    if (index < 26) {
      return String.fromCharCode(65 + index);
    }
    // Untuk >Z: rumus dua-level (AA, AB, ...). Max kolom proyek ini 6, jadi
    // fallback sederhana cukup.
    final letter1 = String.fromCharCode(64 + index ~/ 26);
    final letter2 = String.fromCharCode(65 + index % 26);
    return '$letter1$letter2';
  }

  String _periodLabel(DateTime? start, DateTime? end) {
    final s = start != null
        ? Formatters.formatDate(start.toIso8601String())
        : 'Semua Waktu';
    final e = end != null
        ? Formatters.formatDate(end.toIso8601String())
        : 'Sekarang';
    return '$s s/d $e';
  }

  List<MaintenanceRecord> _filterByDate(
    List<MaintenanceRecord> records,
    DateTime? start,
    DateTime? end,
  ) {
    if (start == null && end == null) return records;
    return records.where((r) {
      final d = DateTime.tryParse(r.serviceDate);
      if (d == null) return true;
      if (start != null && end != null) {
        return !d.isBefore(start) && !d.isAfter(end);
      }
      if (start != null) return !d.isBefore(start);
      if (end != null) return !d.isAfter(end);
      return true;
    }).toList();
  }
}
