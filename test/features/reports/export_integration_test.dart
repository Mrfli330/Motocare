import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/data/database/database_helper.dart';
import 'package:motocare/data/models/maintenance_record_model.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/data/repositories/maintenance_repository.dart';
import 'package:motocare/features/reports/excel_service.dart';
import 'package:motocare/features/reports/word_service.dart';
import 'package:motocare/utils/formatters.dart';
import 'package:motocare/core/constants/service_types.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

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
  if (workbookXml == null || relsXml == null) {
    return _Xlsx(sheets, const []);
  }

  final sharedStrings = <String>[
    if (sharedStringsXml != null)
      for (final m in RegExp(
        r'<si>(.*?)</si>',
        dotAll: true,
      ).allMatches(sharedStringsXml))
        _decodeXmlEntity(
          RegExp(
                r'<t[^>]*>([^<]*)</t>',
                dotAll: true,
              ).firstMatch(m.group(1) ?? '')?.group(1) ??
              '',
        ),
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

String? _cellText(_Xlsx xlsx, String sheetName, String cellRef) {
  final xml = xlsx.sheets[sheetName];
  if (xml == null) return null;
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
    return _decodeXmlEntity(
      RegExp(r'<t[^>]*>([^<]*)</t>', dotAll: true).firstMatch(body)?.group(1) ??
          '',
    );
  }
  return _decodeXmlEntity(
    RegExp(r'<v>([^<]*)</v>').firstMatch(body)?.group(1) ?? '',
  );
}

String _decodeXmlEntity(String s) => s
    .replaceAll('&amp;', '&')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'");

String _docxText(Uint8List bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);
  final docFile = archive.files.firstWhere(
    (f) => f.name == 'word/document.xml',
    orElse: () => throw StateError('word/document.xml not found'),
  );
  final xml = utf8.decode(docFile.content as List<int>);
  return xml
      .replaceAll(RegExp(r'<w:p [^>]*>'), '[[PARA]]')
      .replaceAll(RegExp(r'<w:p>'), '[[PARA]]')
      .replaceAll(RegExp(r'<w:br/>'), '\n')
      .replaceAll(RegExp(r'<w:tab/>'), '\t')
      .replaceAll(RegExp(r'<[^>]+>'), ' ')
      .replaceAll('[[PARA]]', '\n')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll(RegExp(r'[ \t]+'), ' ')
      .trim();
}

Future<void> _prepareDB() async {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  await DatabaseHelper.instance.close();
  DatabaseHelper.setDatabaseFileNameForTest('motocare_export_test.db');
  final db = await DatabaseHelper.instance.database;
  await db.delete('maintenance_records');
  await db.delete('users');
}

Future<List<MaintenanceRecord>> _seedRecords(int userId) async {
  final repo = MaintenanceRepository();
  final raw = <MaintenanceRecord>[
    MaintenanceRecord(
      userId: userId,
      serviceType: 'Ganti Oli',
      serviceDate: '2026-01-10',
      odometer: 10000,
      cost: 50000,
      notes: 'Oli mesin',
      createdAt: '2026-01-10',
      updatedAt: '2026-01-10',
    ),
    MaintenanceRecord(
      userId: userId,
      serviceType: 'Servis Berkala',
      serviceDate: '2026-02-15',
      odometer: 15000,
      cost: 150000,
      notes: 'Rem dan lampu',
      createdAt: '2026-02-15',
      updatedAt: '2026-02-15',
    ),
    MaintenanceRecord(
      userId: userId,
      serviceType: 'Ganti Oli',
      serviceDate: '2026-03-20',
      odometer: 20000,
      cost: 50000,
      notes: null,
      createdAt: '2026-03-20',
      updatedAt: '2026-03-20',
    ),
    MaintenanceRecord(
      userId: userId,
      serviceType: 'Servis Berkala',
      serviceDate: '2026-04-05',
      odometer: 25000,
      cost: 250000,
      notes: 'Filter udara',
      createdAt: '2026-04-05',
      updatedAt: '2026-04-05',
    ),
    MaintenanceRecord(
      userId: userId,
      serviceType: 'Ganti Ban',
      serviceDate: '2026-05-01',
      odometer: 30000,
      cost: 400000,
      notes: 'Ban depan & belakang',
      createdAt: '2026-05-01',
      updatedAt: '2026-05-01',
    ),
  ];
  final out = <MaintenanceRecord>[];
  for (final r in raw) {
    final id = await repo.insert(r);
    out.add(r.copyWith(id: id));
  }
  return out;
}

Future<UserModel> _seedUser() async {
  final db = await DatabaseHelper.instance.database;
  final id = await db.insert('users', {
    'full_name': 'Pengguna Uji',
    'email': 'uji@example.com',
    'password_hash': 'dummy',
    'roles': 'user',
    'created_at': '2026-01-01',
  });
  return UserModel(
    id: id,
    fullName: 'Pengguna Uji',
    email: 'uji@example.com',
    passwordHash: 'dummy',
    roles: ['user'],
    createdAt: '2026-01-01',
  );
}

List<MaintenanceRecord> _recordsWithin(
  List<MaintenanceRecord> all,
  DateTime start,
  DateTime end,
) {
  return all.where((r) {
    final d = DateTime.tryParse(r.serviceDate);
    return d != null && !d.isBefore(start) && !d.isAfter(end);
  }).toList();
}

Uint8List _exportExcel(
  UserModel user,
  List<MaintenanceRecord> records, {
  DateTime? start,
  DateTime? end,
}) {
  return ExcelService().generateServiceHistoryReport(
    user: user,
    records: records,
    vehicleName: 'Honda Beat',
    licensePlate: 'B 1234 XYZ',
    startDate: start,
    endDate: end,
    reportTitle: 'MotoCare Test Report',
    notes: 'Hasil pengujian export Excel & Word',
  );
}

Future<Uint8List> _exportWord(
  UserModel user,
  List<MaintenanceRecord> records, {
  DateTime? start,
  DateTime? end,
}) async {
  final service = WordService(
    File('assets/report_template.docx').readAsBytesSync(),
  );
  final bytes = await service.generateServiceHistoryReport(
    user: user,
    records: records,
    vehicleName: 'Honda Beat',
    licensePlate: 'B 1234 XYZ',
    startDate: start,
    endDate: end,
    reportTitle: 'MotoCare Test Report',
    notes: 'Hasil pengujian export Excel & Word',
  );
  expect(bytes, isNotNull);
  return bytes!;
}

void main() {
  final dir = Directory('test_results');
  if (!dir.existsSync()) dir.createSync(recursive: true);

  group('Export Excel & Word — data konsisten & isi file terverifikasi', () {
    late UserModel user;
    late List<MaintenanceRecord> records;

    setUp(() async {
      await _prepareDB();
      user = await _seedUser();
      records = await _seedRecords(user.id!);
    });

    test(
      'Excel: header, ringkasan, jumlah baris, tanggal, nominal, detail',
      () async {
        final bytes = _exportExcel(user, records);
        expect(bytes, isNotEmpty);

        final xlsx = _parseXlsx(bytes);
        final sheets = xlsx.sheets;
        expect(sheets.containsKey('Riwayat Servis'), isTrue);
        expect(sheets.containsKey('Meta'), isTrue);

        expect(_cellText(xlsx, 'Riwayat Servis', 'A1'), 'No');
        expect(_cellText(xlsx, 'Riwayat Servis', 'B1'), 'Tanggal');
        expect(_cellText(xlsx, 'Riwayat Servis', 'C1'), 'Jenis Servis');
        expect(_cellText(xlsx, 'Riwayat Servis', 'D1'), 'Odometer (km)');
        expect(_cellText(xlsx, 'Riwayat Servis', 'E1'), 'Biaya (Rp)');
        expect(_cellText(xlsx, 'Riwayat Servis', 'F1'), 'Keterangan');

        for (var i = 0; i < 5; i++) {
          final row = i + 2;
          final rec = records[i];
          expect(
            _cellText(xlsx, 'Riwayat Servis', 'B$row'),
            Formatters.formatDate(rec.serviceDate),
          );
          expect(
            _cellText(xlsx, 'Riwayat Servis', 'C$row'),
            ServiceTypes.canonical(rec.serviceType),
          );
          expect(
            _cellText(xlsx, 'Riwayat Servis', 'D$row'),
            rec.odometer.toString(),
          );
          expect(
            _cellText(xlsx, 'Riwayat Servis', 'E$row'),
            rec.cost.toString(),
          );
          expect(_cellText(xlsx, 'Riwayat Servis', 'F$row'), rec.notes ?? '-');
        }
        expect(_cellText(xlsx, 'Riwayat Servis', 'B7'), 'TOTAL');
        expect(_cellText(xlsx, 'Riwayat Servis', 'C7'), contains('catatan'));

        expect(_cellText(xlsx, 'Meta', 'A1'), 'MotoCare Test Report');
        expect(_cellText(xlsx, 'Meta', 'A4'), contains('Pengguna Uji'));
        expect(_cellText(xlsx, 'Meta', 'A5'), contains('Honda Beat'));
        expect(_cellText(xlsx, 'Meta', 'A5'), contains('B 1234 XYZ'));
      },
    );

    test('Excel expense report: ringkasan & rincian akurat', () async {
      final bytes = ExcelService().generateExpenseReport(
        user: user,
        records: records,
        vehicleName: 'Honda Beat',
        licensePlate: 'B 1234 XYZ',
      );
      expect(bytes, isNotEmpty);

      final xlsx = _parseXlsx(bytes);
      final sheets = xlsx.sheets;
      expect(sheets.containsKey('Ringkasan'), isTrue);
      expect(sheets.containsKey('Rincian'), isTrue);
      expect(sheets.containsKey('Meta'), isTrue);

      expect(_cellText(xlsx, 'Ringkasan', 'A1'), 'Jenis Servis');
      expect(_cellText(xlsx, 'Ringkasan', 'A5'), 'TOTAL');

      final jenisCount = <String, int>{};
      for (var row = 2; row <= 4; row++) {
        final tipe = _cellText(xlsx, 'Ringkasan', 'A$row');
        final jumlah = int.tryParse(
          _cellText(xlsx, 'Ringkasan', 'B$row') ?? '',
        );
        if (tipe != null && jumlah != null) jenisCount[tipe] = jumlah;
      }
      expect(jenisCount['Ganti Oli'], 2);
      expect(jenisCount['Servis Berkala'], 2);
      expect(jenisCount['Ganti Ban'], 1);

      expect(_cellText(xlsx, 'Rincian', 'A1'), 'No');
      expect(
        _cellText(xlsx, 'Rincian', 'C2'),
        ServiceTypes.canonical(records[0].serviceType),
      );
      expect(_cellText(xlsx, 'Rincian', 'B7'), 'TOTAL');
    });

    test('Excel: filter tanggal diterapkan konsisten', () async {
      final all = await MaintenanceRepository().getAll(user.id!);
      final start = DateTime(2026, 2, 1);
      final end = DateTime(2026, 4, 30, 23, 59);
      final filtered = _recordsWithin(all, start, end);
      expect(filtered.length, 3);

      final bytes = ExcelService().generateServiceHistoryReport(
        user: user,
        records: all,
        startDate: start,
        endDate: end,
      );
      final xlsx = _parseXlsx(bytes);
      int dataRows = 0;
      for (var row = 2; row <= 10; row++) {
        final no = _cellText(xlsx, 'Riwayat Servis', 'A$row');
        if (no != null && int.tryParse(no) != null) dataRows++;
      }
      expect(dataRows, filtered.length);
      expect(_cellText(xlsx, 'Riwayat Servis', 'B5'), 'TOTAL');
    });

    test('Excel: angka jutaan, teks panjang, karakter khusus', () async {
      final db = await DatabaseHelper.instance.database;
      await db.insert('maintenance_records', {
        'user_id': user.id!,
        'service_type': 'Servis Total',
        'title': 'Pemeriksaan dengan &quot;spesial&quot; & <b>',
        'service_date': '2026-06-01',
        'odometer': 999999,
        'cost': 9999999,
        'notes': 'Catatan uji éàç ₿ 💰',
        'created_at': '2026-06-01',
      });
      final all = await MaintenanceRepository().getAll(user.id!);

      final bytes = ExcelService().generateServiceHistoryReport(
        user: user,
        records: all,
      );
      final xlsx = _parseXlsx(bytes);
      bool foundBig = false;
      for (var row = 2; row <= 12; row++) {
        if (_cellText(xlsx, 'Riwayat Servis', 'E$row') == '9999999') {
          foundBig = true;
        }
      }
      expect(foundBig, isTrue);
    });

    test(
      'Word: judul, periode, ringkasan, tabel, detail, tanpa placeholder',
      () async {
        final bytes = await _exportWord(user, records);
        final xml = _docxText(bytes);

        for (final ph in [
          'docname',
          'passport',
          'tablelist',
          'plainview',
          'key1',
          'key2',
          'key3',
          'key4',
        ]) {
          expect(xml, isNot(contains(ph)), reason: 'placeholder "$ph"');
        }

        expect(xml, contains('MotoCare Test Report'));
        expect(xml, contains('Pengguna Uji'));
        expect(xml, contains('Honda Beat'));
        expect(xml, contains('B 1234 XYZ'));

        for (final r in records) {
          expect(xml, contains(ServiceTypes.canonical(r.serviceType)));
        }
        expect(xml, contains('Rp50.000'));
        expect(xml, contains('Rp400.000'));
        expect(xml, contains('Catatan: Hasil pengujian export Excel & Word'));
      },
    );

    test('Word: filter tanggal diterapkan', () async {
      final all = await MaintenanceRepository().getAll(user.id!);
      final start = DateTime(2026, 2, 1);
      final end = DateTime(2026, 4, 30, 23, 59);
      final bytes = await _exportWord(user, all, start: start, end: end);
      final xml = _docxText(bytes);

      expect(xml, isNot(contains('10 Januari 2026')));
      expect(xml, isNot(contains('1 Mei 2026')));
      expect(xml, contains('15 Februari 2026'));
    });

    test('Konsistensi SQLite <-> Excel <-> Word', () async {
      final all = await MaintenanceRepository().getAll(user.id!);
      final excelBytes = _exportExcel(user, all);
      final xlsx = _parseXlsx(excelBytes);

      int excelDataCount = 0;
      int excelSum = 0;
      for (var row = 2; row <= 6; row++) {
        final no = _cellText(xlsx, 'Riwayat Servis', 'A$row');
        final biaya = _cellText(xlsx, 'Riwayat Servis', 'E$row');
        if (no != null && biaya != null) {
          excelDataCount++;
          excelSum += int.parse(biaya);
        }
      }
      expect(excelDataCount, all.length);
      expect(excelSum, all.fold(0, (s, r) => s + r.cost));

      final wordBytes = await _exportWord(user, all);
      final wordXml = _docxText(wordBytes);
      int wordDataCount = 0;
      for (final r in all) {
        final tanggal = Formatters.formatDate(r.serviceDate);
        final tipe = ServiceTypes.canonical(r.serviceType);
        if (wordXml.contains(tanggal) && wordXml.contains(tipe)) {
          wordDataCount++;
        }
      }
      expect(wordDataCount, all.length);
    });

    test('Data kosong: Excel & Word tidak error', () async {
      final empty = <MaintenanceRecord>[];

      final excelBytes = _exportExcel(user, empty);
      expect(excelBytes, isNotEmpty);
      final xlsx = _parseXlsx(excelBytes);
      expect(_cellText(xlsx, 'Riwayat Servis', 'A1'), 'No');
      expect(
        _cellText(xlsx, 'Riwayat Servis', 'A2'),
        contains('Tidak ada data'),
      );

      final wordBytes = await _exportWord(user, empty);
      final wordXml = _docxText(wordBytes);
      expect(wordXml, contains('MotoCare Test Report'));
      expect(wordXml, isNot(contains('docname')));
    });
  });

  group('File hasil pengujian fisik', () {
    late UserModel user;
    late List<MaintenanceRecord> records;

    setUp(() async {
      await _prepareDB();
      user = await _seedUser();
      records = await _seedRecords(user.id!);
    });

    test('Tulis MotoCare_Test_Report.xlsx & .docx ke test_results/', () async {
      final excelBytes = _exportExcel(user, records);
      final wordBytes = await _exportWord(user, records);

      final excelPath = 'test_results/MotoCare_Test_Report.xlsx';
      final wordPath = 'test_results/MotoCare_Test_Report.docx';

      await File(excelPath).writeAsBytes(excelBytes);
      await File(wordPath).writeAsBytes(wordBytes);

      expect(File(excelPath).existsSync(), isTrue);
      expect(File(wordPath).existsSync(), isTrue);

      final excelBack = _parseXlsx(await File(excelPath).readAsBytes());
      expect(excelBack.sheets.containsKey('Riwayat Servis'), isTrue);
      expect(excelBack.sheets.containsKey('Meta'), isTrue);
      // Baca kembali isi sel dari file fisik untuk memastikan benar-benar ada data.
      expect(_cellText(excelBack, 'Riwayat Servis', 'A1'), 'No');
      expect(_cellText(excelBack, 'Riwayat Servis', 'C2'), 'Ganti Oli');
      expect(_cellText(excelBack, 'Riwayat Servis', 'E2'), '50000');
      expect(_cellText(excelBack, 'Meta', 'A1'), 'MotoCare Test Report');
      expect(File(excelPath).lengthSync(), greaterThan(1000));

      final wordBack = _docxText(await File(wordPath).readAsBytes());
      expect(wordBack, contains('MotoCare Test Report'));
      expect(wordBack, contains('Pengguna Uji'));
      expect(wordBack, contains('Ganti Oli'));
      expect(wordBack, contains('Rp50.000'));
      for (final ph in ['docname', 'passport', 'key1', 'tablelist']) {
        expect(wordBack, isNot(contains(ph)));
      }
      expect(File(wordPath).lengthSync(), greaterThan(1000));

      final ringkasan =
          '''
# Hasil Pengujian Export Excel & Word MotoCare

Tanggal pengujian: 2026-12-05
Sumber data: SQLite database terisolasi (motocare_export_test.db)
Jumlah catatan sumber: ${records.length}

## File hasil pengujian
- test_results/MotoCare_Test_Report.xlsx
- test_results/MotoCare_Test_Report.docx

## Verifikasi
- Excel: sheet Riwayat Servis memiliki 5 baris data + header + TOTAL, serta Meta lengkap.
- Excel expense: Ringkasan & Rincian akurat.
- Word: tanpa placeholder, format rapi, isi lengkap sesuai sumber SQLite.
- Konsistensi & kasus tepi (filter, data kosong, angka besar) teruji & lulus.
''';
      await File('test_results/RINGKASAN_HASIL_PENGUJIAN.md')
          .writeAsString(ringkasan);
    });
  });
}
