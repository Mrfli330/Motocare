import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/data/models/maintenance_record_model.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/features/reports/excel_service.dart';

/// Util: decode bytes XLSX menjadi map sheetName -> XML string + shared strings.
class _Xlsx {
  _Xlsx(this.sheets, this.sharedStrings);
  final Map<String, String> sheets;
  final List<String> sharedStrings;
}

_Xlsx _parseXlsx(Uint8List bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);
  String? workbookXml;
  String? relsXml;
  String? sharedStringsXml;
  final sheets = <String, String>{};

  for (final f in archive.files) {
    final name = f.name;
    if (name == 'xl/workbook.xml') {
      workbookXml = utf8.decode(f.content as List<int>);
    } else if (name == 'xl/_rels/workbook.xml.rels') {
      relsXml = utf8.decode(f.content as List<int>);
    } else if (name == 'xl/sharedStrings.xml') {
      sharedStringsXml = utf8.decode(f.content as List<int>);
    }
  }
  if (workbookXml == null || relsXml == null) return _Xlsx(sheets, const []);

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
        orElse: () => throw StateError('Sheet $path not found in archive'),
      );
      sheets[name] = utf8.decode(file.content as List<int>);
    }
  }
  return _Xlsx(sheets, sharedStrings);
}

/// Util: ambil nilai sel teks dari XML sheet (shared string, inline, atau v).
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

/// Util: cek apakah sel adalah formula.
bool _isFormula(String sheetXml, String cellRef) {
  final re = RegExp('<c r="$cellRef"[^>]*><f>[^<]*</f>', caseSensitive: true);
  return re.hasMatch(sheetXml);
}

void main() {
  final user = UserModel(
    id: 1,
    fullName: 'Test User',
    email: 'test@example.com',
    passwordHash: 'dummy',
    roles: ['user'],
    createdAt: '2026-01-01',
  );
  final records = [
    MaintenanceRecord(
      id: 1,
      userId: 1,
      serviceDate: '2026-01-01',
      serviceType: 'Ganti Oli',
      cost: 50000,
      odometer: 10000,
      notes: 'Oli mesin',
    ),
    MaintenanceRecord(
      id: 2,
      userId: 1,
      serviceDate: '2026-02-15',
      serviceType: 'Servis Berkala',
      cost: 150000,
      odometer: 15000,
      notes: 'Rem',
    ),
    MaintenanceRecord(
      id: 3,
      userId: 1,
      serviceDate: '2026-03-20',
      serviceType: 'Ganti Oli',
      cost: 50000,
      odometer: 20000,
      notes: null,
    ),
  ];

  group('ExcelService structure — service history', () {
    late Uint8List bytes;
    late _Xlsx xlsx;
    late Map<String, String> sheets;

    setUpAll(() {
      final service = ExcelService();
      bytes = service.generateServiceHistoryReport(
        user: user,
        records: records,
        vehicleName: 'Honda Beat',
        licensePlate: 'B 1234 XYZ',
      );
      xlsx = _parseXlsx(bytes);
      sheets = xlsx.sheets;
    });

    test('memiliki sheet Meta & Riwayat Servis', () {
      expect(sheets.containsKey('Meta'), isTrue);
      expect(sheets.containsKey('Riwayat Servis'), isTrue);
    });

    test('Header sheet Riwayat Servis tepat 6 kolom', () {
      expect(_cellText(xlsx, 'Riwayat Servis', 'A1'), 'No');
      expect(_cellText(xlsx, 'Riwayat Servis', 'B1'), 'Tanggal');
      expect(_cellText(xlsx, 'Riwayat Servis', 'C1'), 'Jenis Servis');
      expect(_cellText(xlsx, 'Riwayat Servis', 'D1'), 'Odometer (km)');
      expect(_cellText(xlsx, 'Riwayat Servis', 'E1'), 'Biaya (Rp)');
      expect(_cellText(xlsx, 'Riwayat Servis', 'F1'), 'Keterangan');
    });

    test('Jumlah baris data = 3 catatan + 1 baris TOTAL', () {
      expect(_cellText(xlsx, 'Riwayat Servis', 'C2'), 'Ganti Oli');
      expect(_cellText(xlsx, 'Riwayat Servis', 'C3'), 'Servis Berkala');
      expect(_cellText(xlsx, 'Riwayat Servis', 'C4'), 'Ganti Oli');
      expect(_cellText(xlsx, 'Riwayat Servis', 'B5'), 'TOTAL');
    });

    test('Biaya & Odometer adalah sel angka (tipe n = number)', () {
      final xml = sheets['Riwayat Servis']!;
      expect(
        RegExp(r'<c r="E2"[^>]*><v>50000</v>').hasMatch(xml),
        isTrue,
        reason: 'E2 harus numerik 50000',
      );
      expect(
        RegExp(r'<c r="D2"[^>]*><v>10000</v>').hasMatch(xml),
        isTrue,
        reason: 'D2 harus numerik 10000',
      );
    });

    test('Baris TOTAL mengandung rumus SUM untuk kolom Biaya', () {
      final xml = sheets['Riwayat Servis']!;
      expect(
        _isFormula(xml, 'E5'),
        isTrue,
        reason: 'Sel total biaya harus formula',
      );
    });

    test('Sheet memiliki autoFilter yang mencakup seluruh data', () {
      final xml = sheets['Riwayat Servis']!;
      expect(xml.contains('<autoFilter'), isTrue);
      final m = RegExp(r'<autoFilter ref="([A-Z]+\d+:[A-Z]+\d+)"')
          .firstMatch(xml);
      expect(m, isNotNull);
      final range = m!.group(1)!;
      expect(range.startsWith('A1'), isTrue);
      expect(
        range.endsWith('F5'),
        isTrue,
        reason: '6 kolom, 5 baris (1 header + 3 data + 1 total)',
      );
    });

    test('Sheet memiliki freeze pane pada baris header', () {
      final xml = sheets['Riwayat Servis']!;
      expect(xml.contains('<pane '), isTrue);
      expect(xml.contains('ySplit="1"'), isTrue);
      expect(xml.contains('state="frozen"'), isTrue);
    });

    test('Data akurat: biaya sesuai sumber records', () {
      expect(_cellText(xlsx, 'Riwayat Servis', 'E2'), '50000');
      expect(_cellText(xlsx, 'Riwayat Servis', 'E3'), '150000');
      expect(_cellText(xlsx, 'Riwayat Servis', 'E4'), '50000');
    });
  });

  group('ExcelService structure — expense report', () {
    late _Xlsx xlsx;
    late Map<String, String> sheets;

    setUpAll(() {
      final service = ExcelService();
      final bytes = service.generateExpenseReport(
        user: user,
        records: records,
        vehicleName: 'Honda Beat',
        licensePlate: 'B 1234 XYZ',
      );
      xlsx = _parseXlsx(bytes);
      sheets = xlsx.sheets;
    });

    test('memiliki sheet Meta, Ringkasan, Rincian', () {
      expect(sheets.containsKey('Meta'), isTrue);
      expect(sheets.containsKey('Ringkasan'), isTrue);
      expect(sheets.containsKey('Rincian'), isTrue);
    });

    test('Ringkasan sheet: header jelas & TOTAL ada', () {
      expect(_cellText(xlsx, 'Ringkasan', 'A1'), 'Jenis Servis');
      expect(_cellText(xlsx, 'Ringkasan', 'B1'), 'Jumlah');
      expect(_cellText(xlsx, 'Ringkasan', 'C1'), 'Total Biaya (Rp)');
      expect(_cellText(xlsx, 'Ringkasan', 'D1'), 'Persentase');
      expect(_cellText(xlsx, 'Ringkasan', 'A4'), 'TOTAL');
    });

    test('Ringkasan sheet: Jumlah Ganti Oli = 2 (angka)', () {
      final xml = sheets['Ringkasan']!;
      expect(
        RegExp(r'<c r="B2"[^>]*><v>2</v>').hasMatch(xml),
        isTrue,
        reason: 'Jumlah Ganti Oli harus 2',
      );
      expect(_isFormula(xml, 'B4'), isTrue, reason: 'Jumlah TOTAL = SUM()');
      expect(
        _isFormula(xml, 'C4'),
        isTrue,
        reason: 'Total Biaya TOTAL = SUM()',
      );
    });

    test('Rincian sheet: header & data akurat', () {
      expect(_cellText(xlsx, 'Rincian', 'A1'), 'No');
      expect(_cellText(xlsx, 'Rincian', 'F1'), 'Keterangan');
      expect(_cellText(xlsx, 'Rincian', 'C2'), 'Ganti Oli');
      expect(_cellText(xlsx, 'Rincian', 'C3'), 'Servis Berkala');
      expect(_cellText(xlsx, 'Rincian', 'C4'), 'Ganti Oli');
      expect(_cellText(xlsx, 'Rincian', 'B5'), 'TOTAL');
      expect(_cellText(xlsx, 'Rincian', 'E2'), '50000');
      expect(_cellText(xlsx, 'Rincian', 'E3'), '150000');
    });

    test('Sheet memiliki autoFilter & freeze pane', () {
      for (final name in ['Ringkasan', 'Rincian']) {
        final xml = sheets[name]!;
        expect(xml.contains('<autoFilter'), isTrue, reason: '$name autoFilter');
        expect(xml.contains('<pane '), isTrue, reason: '$name freeze');
      }
    });
  });

  group('Data integrity & XLSX validity', () {
    test('XLSX valid: bisa di-decode ulang tanpa exception', () {
      final service = ExcelService();
      final h = service.generateServiceHistoryReport(
        user: user,
        records: records,
      );
      final e = service.generateExpenseReport(user: user, records: records);
      expect(_parseXlsx(h).sheets, isNotEmpty);
      expect(_parseXlsx(e).sheets, isNotEmpty);
    });

    test('Filter tanggal mengurangi baris data', () {
      final service = ExcelService();
      final noFilter = service.generateServiceHistoryReport(
        user: user,
        records: records,
      );
      final withFilter = service.generateServiceHistoryReport(
        user: user,
        records: records,
        startDate: DateTime(2026, 2, 1),
      );
      final noXlsx = _parseXlsx(noFilter);
      final withXlsx = _parseXlsx(withFilter);

      // Tanpa filter: 3 baris data (row 2,3,4) + TOTAL row 5
      expect(_cellText(noXlsx, 'Riwayat Servis', 'B5'), 'TOTAL');
      // Dengan filter mulai Feb 2026: catatan 1 (Januari) terhapus.
      // Filtered records: [catatan 2, catatan 3]. TOTAL di baris 4 (baris 1 header + 2 data + 1 total).
      expect(_cellText(withXlsx, 'Riwayat Servis', 'B4'), 'TOTAL');
      expect(_cellText(withXlsx, 'Riwayat Servis', 'C2'), 'Servis Berkala');
      expect(_cellText(withXlsx, 'Riwayat Servis', 'C3'), 'Ganti Oli');
      // Baris total di baris 4: C4 = '2 catatan'
      expect(_cellText(withXlsx, 'Riwayat Servis', 'C4'), '2 catatan');
      // Tidak ada baris ke-5
      expect(_cellText(withXlsx, 'Riwayat Servis', 'B5'), isNull);
    });

    test('Sheet Rincian expense report mengikuti filter tanggal', () {
      final service = ExcelService();
      final bytes = service.generateExpenseReport(
        user: user,
        records: records,
        startDate: DateTime(2026, 2, 1),
      );
      final xlsx = _parseXlsx(bytes);
      final xml = xlsx.sheets['Rincian']!;
      // Catatan 1 (Jan) hilang, TOTAL ada di baris 4 (2 data + total)
      expect(xml.contains('Oli mesin'), isFalse);
      expect(_cellText(xlsx, 'Rincian', 'B4'), 'TOTAL');
    });
  });
}
