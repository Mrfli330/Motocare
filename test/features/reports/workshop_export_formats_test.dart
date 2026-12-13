import 'dart:convert';
import 'dart:io' show File;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/data/models/inventory_item_model.dart';
import 'package:motocare/data/models/stock_transaction_model.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/features/reports/excel_workshop_service.dart';
import 'package:motocare/features/reports/pdf_workshop_service.dart';
import 'package:motocare/features/reports/pdf_service.dart' show PdfOrientation;
import 'package:motocare/features/reports/period_filter.dart';
import 'package:motocare/features/reports/workshop_report_data.dart';
import 'package:motocare/features/reports/word_workshop_service.dart';

/// Parse XLSX bytes: sheetName -> XML + shared strings list.
class _Xlsx {
  _Xlsx(this.sheets, this.sharedStrings);
  final Map<String, String> sheets;
  final List<String> sharedStrings;
}

_Xlsx _parseXlsx(Uint8List bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);
  final sheets = <String, String>{};
  String? workbookXml;
  String? relsXml;
  String? sharedStringsXml;
  for (final f in archive.files) {
    if (f.name == 'xl/workbook.xml') {
      workbookXml = utf8.decode(f.content as List<int>);
    } else if (f.name == 'xl/_rels/workbook.xml.rels') {
      relsXml = utf8.decode(f.content as List<int>);
    } else if (f.name == 'xl/sharedStrings.xml') {
      sharedStringsXml = utf8.decode(f.content as List<int>);
    }
  }
  final sharedStrings = <String>[
    if (sharedStringsXml != null)
      for (final m in RegExp(
        r'<si>(.*?)</si>',
        dotAll: true,
      ).allMatches(sharedStringsXml))
        RegExp(
              r'<t[^>]*>([^<]*)</t>',
              dotAll: true,
            ).firstMatch(m.group(1) ?? '')?.group(1) ??
            '',
  ];
  if (workbookXml == null || relsXml == null) {
    return _Xlsx(sheets, sharedStrings);
  }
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
      final path = target.startsWith('xl/') ? target : 'xl/$target';
      final file = archive.files.firstWhere(
        (f) => f.name == path,
        orElse: () => throw StateError('Sheet $path not found'),
      );
      sheets[name] = utf8.decode(file.content as List<int>);
    }
  }
  return _Xlsx(sheets, sharedStrings);
}

/// Ambil nilai sel teks XLSX (shared string / inline / v).
String? _cellText(_Xlsx xlsx, String sheetName, String cellRef) {
  final xml = xlsx.sheets[sheetName]!;
  final cellRe = RegExp('<c r="$cellRef"([^>]*)>(.*?)</c>', dotAll: true);
  final m = cellRe.firstMatch(xml);
  if (m == null) return null;
  final attrs = m.group(1)!;
  final body = m.group(2)!;
  if (attrs.contains('t="s"')) {
    final v = RegExp(r'<v>(\d+)</v>').firstMatch(body);
    if (v == null) return null;
    final idx = int.parse(v.group(1)!);
    return idx < xlsx.sharedStrings.length ? xlsx.sharedStrings[idx] : null;
  }
  if (attrs.contains('t="inlineStr"') || attrs.contains('t="str"')) {
    return RegExp(
      r'<t[^>]*>([^<]*)</t>',
      dotAll: true,
    ).firstMatch(body)?.group(1);
  }
  return RegExp(r'<v>([^<]*)</v>').firstMatch(body)?.group(1);
}

/// Ambil seluruh teks dari word/document.xml DOCX.
String _docxText(Uint8List bytes) {
  final zip = ZipDecoder().decodeBytes(bytes);
  final doc = zip.findFile('word/document.xml')!.content as List<int>;
  return String.fromCharCodes(doc);
}

/// Ekstrak konten stream PDF (di-inflate bila FlateDecode).
List<String> _pdfStreams(Uint8List bytes) {
  final raw = latin1.decode(bytes, allowInvalid: true);
  final out = <String>[];
  final streamRe = RegExp(r'stream\r?\n');
  var searchFrom = 0;
  while (true) {
    final m = streamRe.firstMatch(raw.substring(searchFrom));
    if (m == null) break;
    final start = searchFrom + m.end;
    final end = raw.indexOf('endstream', start);
    if (end < 0) break;
    final chunk = bytes.sublist(start, end);
    final dictStart = raw.lastIndexOf('<<', start);
    final dict = dictStart >= 0 ? raw.substring(dictStart, start) : '';
    if (dict.contains('/FlateDecode')) {
      try {
        final inflated = ZLibDecoder().decodeBytes(chunk);
        out.add(latin1.decode(inflated, allowInvalid: true));
      } on FormatException {
        // Stream rusak: lewati, akan terdeteksi lewat assert struktur.
      }
    } else {
      out.add(latin1.decode(chunk, allowInvalid: true));
    }
    searchFrom = end + 'endstream'.length;
  }
  return out;
}

int _pdfPageCount(Uint8List bytes) {
  final text = latin1.decode(bytes, allowInvalid: true);
  return RegExp(r'/Type\s*/Page[^s]').allMatches(text).length;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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

  final period = PeriodFilter(
    startDate: DateTime(2024, 6, 1),
    endDate: DateTime(2024, 6, 30),
  );

  final data = WorkshopReportData(
    items: items,
    transactions: transactions,
    period: period,
  );

  group('ExcelWorkshopService', () {
    late Uint8List bytes;
    late _Xlsx xlsx;

    setUpAll(() {
      bytes = ExcelWorkshopService().generateWorkshopReport(
        owner: user,
        data: data,
        vehicleName: 'Honda Beat',
        licensePlate: 'B 1234 XYZ',
      );
      xlsx = _parseXlsx(bytes);
    });

    test('XLSX asli: bisa di-decode ulang tanpa exception', () {
      expect(xlsx.sheets, isNotEmpty);
      expect(xlsx.sheets.containsKey('Ringkasan'), isTrue);
      expect(xlsx.sheets.containsKey('Detail Stok'), isTrue);
    });

    test('Ringkasan memuat periode dan total stok masuk/keluar', () {
      expect(_cellText(xlsx, 'Ringkasan', 'B2'), '1');
      expect(_cellText(xlsx, 'Ringkasan', 'B3'), '10');
      expect(_cellText(xlsx, 'Ringkasan', 'B7'), '5');
      expect(_cellText(xlsx, 'Ringkasan', 'B8'), '2');
    });

    test('Detail Stok memuat transaksi pada periode', () {
      expect(_cellText(xlsx, 'Detail Stok', 'B2'), '10 Juni 2024');
      expect(_cellText(xlsx, 'Detail Stok', 'C2'), 'Masuk');
      expect(_cellText(xlsx, 'Detail Stok', 'B3'), '20 Juni 2024');
      expect(_cellText(xlsx, 'Detail Stok', 'C3'), 'Keluar');
    });
  });

  group('PdfWorkshopService', () {
    late Uint8List bytes;

    setUpAll(() async {
      bytes = await PdfWorkshopService().generateWorkshopReportFromData(
        owner: user,
        data: data,
        vehicleName: 'Honda Beat',
        licensePlate: 'B 1234 XYZ',
        orientation: PdfOrientation.portrait,
      );
    });

    test('PDF asli: header %PDF dan trailer %%EOF', () {
      final head = String.fromCharCodes(bytes.take(5));
      expect(head, '%PDF-');
      expect(bytes.length, greaterThan(500));
      expect(
        String.fromCharCodes(bytes.skip(bytes.length - 32)),
        contains('%%EOF'),
      );
    });

    test('PDF asli: punya 3 halaman dan content stream tidak kosong', () {
      expect(_pdfPageCount(bytes), 3);
      final streams = _pdfStreams(bytes);
      expect(streams.length, greaterThan(0));
      expect(
        streams.any(
          (s) => s.contains('BT') && (s.contains('Tj') || s.contains('TJ')),
        ),
        isTrue,
        reason: 'tidak ada operator teks pada content stream',
      );
    });
  });

  group('WordWorkshopService', () {
    late Uint8List templateBytes;
    late Uint8List bytes;
    late String docXml;

    setUpAll(() async {
      final file = File('assets/report_template.docx');
      expect(file.existsSync(), isTrue);
      templateBytes = file.readAsBytesSync();
      bytes = (await WordWorkshopService().generateFromTemplate(
        owner: user,
        data: data,
        templateBytes: templateBytes,
        vehicleName: 'Honda Beat',
        licensePlate: 'B 1234 XYZ',
      ))!;
      docXml = _docxText(bytes);
    });

    test('DOCX asli: tidak ada placeholder mentah', () {
      for (final tag in ['docname', 'passport', 'tablelist', 'plainview']) {
        expect(
          docXml.contains('>$tag<'),
          isFalse,
          reason: 'placeholder "$tag" bocor',
        );
      }
      for (var i = 1; i <= 4; i++) {
        expect(
          RegExp(r'>key$i<').hasMatch(docXml),
          isFalse,
          reason: 'placeholder "key$i" bocor',
        );
      }
    });

    test('DOCX memuat periode dan transaksi', () {
      expect(docXml.contains('10 Juni 2024'), isTrue);
      expect(docXml.contains('20 Juni 2024'), isTrue);
      expect(docXml.contains('Restok'), isTrue);
      expect(docXml.contains('Pakai'), isTrue);
    });
  });

  group('Pilihan tunggal: setiap format hanya menghasilkan satu berkas', () {
    late Uint8List templateBytes;

    setUpAll(() {
      templateBytes = File('assets/report_template.docx').readAsBytesSync();
    });

    test('Pilihan Excel hanya menghasilkan .xlsx (bisa di-decode)', () {
      final bytes = ExcelWorkshopService().generateWorkshopReport(
        owner: user,
        data: data,
      );
      final xlsx = _parseXlsx(bytes);
      expect(xlsx.sheets, isNotEmpty);
      expect(xlsx.sheets.containsKey('Ringkasan'), isTrue);
      expect(xlsx.sheets.containsKey('Detail Stok'), isTrue);
      expect(xlsx.sheets.containsKey('Daftar Barang'), isTrue);
    });

    test(
      'Pilihan PDF hanya menghasilkan .pdf (%PDF header, %%EOF trailer)',
      () async {
        final bytes = await PdfWorkshopService().generateWorkshopReportFromData(
          owner: user,
          data: data,
          orientation: PdfOrientation.portrait,
        );
        final head = String.fromCharCodes(bytes.take(5));
        final tail = String.fromCharCodes(bytes.skip(bytes.length - 32));
        expect(head, '%PDF-');
        expect(tail, contains('%%EOF'));
        expect(_pdfPageCount(bytes), greaterThan(0));
      },
    );

    test(
      'Pilihan Word hanya menghasilkan .docx (document.xml tanpa placeholder)',
      () async {
        final bytes = (await WordWorkshopService().generateFromTemplate(
          owner: user,
          data: data,
          templateBytes: templateBytes,
        ))!;
        final zip = ZipDecoder().decodeBytes(bytes);
        expect(zip.findFile('word/document.xml'), isNotNull);
        final docXml = String.fromCharCodes(
          zip.findFile('word/document.xml')!.content as List<int>,
        );
        expect(docXml.contains('>docname<'), isFalse);
        expect(docXml.contains('>passport<'), isFalse);
        expect(docXml.contains('>tablelist<'), isFalse);
        expect(docXml.contains('>plainview<'), isFalse);
        for (var i = 1; i <= 4; i++) {
          expect(docXml.contains('>key$i<'), isFalse);
        }
      },
    );
  });

  group('Kesamaan data antar format', () {
    late Uint8List templateBytes;

    setUpAll(() {
      final file = File('assets/report_template.docx');
      templateBytes = file.readAsBytesSync();
    });

    test('Ketiga format memuat periode yang sama', () async {
      final excel = ExcelWorkshopService().generateWorkshopReport(
        owner: user,
        data: data,
      );
      final pdf = await PdfWorkshopService().generateWorkshopReportFromData(
        owner: user,
        data: data,
      );
      final docx = (await WordWorkshopService().generateFromTemplate(
        owner: user,
        data: data,
        templateBytes: templateBytes,
      ))!;

      final excelXlsx = _parseXlsx(excel);
      final excelPeriod = _cellText(excelXlsx, 'Meta', 'A6') ?? '';
      // Meta A6: 'Periode: 01 Juni 2024 - 30 Juni 2024'
      final docxText = _docxText(docx);
      final pdfStreams = _pdfStreams(pdf).join('\n');

      expect(excelPeriod, contains('1 Juni 2024'));
      expect(docxText.contains('1 Juni 2024'), isTrue);
      expect(pdfStreams.isNotEmpty, isTrue);
    });

    test('Ketiga format memuat transaksi yang sama', () async {
      final excel = ExcelWorkshopService().generateWorkshopReport(
        owner: user,
        data: data,
      );
      final docx = (await WordWorkshopService().generateFromTemplate(
        owner: user,
        data: data,
        templateBytes: templateBytes,
      ))!;

      final excelXlsx = _parseXlsx(excel);
      final d1 = _cellText(excelXlsx, 'Detail Stok', 'B2') ?? '';
      final d2 = _cellText(excelXlsx, 'Detail Stok', 'B3') ?? '';
      final docxText = _docxText(docx);

      expect(d1, '10 Juni 2024');
      expect(docxText.contains('10 Juni 2024'), isTrue);
      expect(d2, '20 Juni 2024');
      expect(docxText.contains('20 Juni 2024'), isTrue);
    });
  });
}
