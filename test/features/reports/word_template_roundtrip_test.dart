import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/data/models/maintenance_record_model.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/features/reports/word_service.dart';

/// Regression test: docx_template's SdtView.parse() requires w:id on every
/// content control. Without it tags are never registered, so TagPolicy.removeAll
/// cannot strip them and raw placeholders leak into the generated document.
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
      serviceDate: '2026-05-01',
      serviceType: 'Ganti Oli',
      cost: 50000,
      odometer: 10000,
      notes: 'Oli mesin',
    ),
  ];

  late Uint8List templateBytes;
  late String documentXml;

  setUp(() {
    final file = File('assets/report_template.docx');
    expect(
      file.existsSync(),
      isTrue,
      reason: 'assets/report_template.docx missing',
    );
    templateBytes = file.readAsBytesSync();

    final zip = ZipDecoder().decodeBytes(templateBytes);
    final doc = zip.findFile('word/document.xml')!.content as List<int>;
    documentXml = String.fromCharCodes(doc);
    final sdtPrBlocks = RegExp(
      r'<w:sdtPr>.*?</w:sdtPr>',
      dotAll: true,
    ).allMatches(documentXml);
    expect(sdtPrBlocks.length, greaterThan(0));
    for (final b in sdtPrBlocks) {
      expect(
        b.group(0)!.contains('<w:id '),
        isTrue,
        reason: 'SDT block missing <w:id>: ${b.group(0)}',
      );
    }
  });

  Future<String> generateAndExtractText(WordService svc) async {
    final bytes = await svc.generateServiceHistoryReport(
      user: user,
      records: records,
      vehicleName: 'Honda Beat',
      licensePlate: 'B 1234 XYZ',
    );
    expect(bytes, isNotNull);
    final zip = ZipDecoder().decodeBytes(bytes!);
    final doc = zip.findFile('word/document.xml')!.content as List<int>;
    return String.fromCharCodes(doc);
  }

  test('Generated docx contains no raw template placeholders', () async {
    final svc = WordService(templateBytes);
    final xml = await generateAndExtractText(svc);

    for (final tag in ['docname', 'passport', 'tablelist', 'plainview']) {
      expect(
        xml.contains('>$tag<'),
        isFalse,
        reason: 'raw placeholder leaked for "$tag"',
      );
    }
    for (var i = 1; i <= 4; i++) {
      expect(
        RegExp(r'>key$i<').hasMatch(xml),
        isFalse,
        reason: 'raw placeholder leaked for "key$i"',
      );
    }
  });

  test('Generated docx contains substituted real data', () async {
    final svc = WordService(templateBytes);
    final xml = await generateAndExtractText(svc);

    expect(
      xml.contains('Laporan Riwayat Servis'),
      isTrue,
      reason: 'docname value not substituted',
    );
    expect(
      xml.contains('Test User'),
      isTrue,
      reason: 'passport/person not substituted',
    );
    expect(
      xml.contains('Honda Beat'),
      isTrue,
      reason: 'vehicle not substituted',
    );
    expect(xml.contains('B 1234 XYZ'), isTrue, reason: 'plate not substituted');
    expect(
      xml.contains('Ganti Oli'),
      isTrue,
      reason: 'service record not in table',
    );
    expect(xml.contains('50.000'), isTrue, reason: 'record cost not in table');
  });

  test('Template shipped in assets is the fixed version', () {
    expect(
      RegExp(r'<w:id w:val=').firstMatch(documentXml),
      isNotNull,
      reason: 'template SDTs must have <w:id> for docx_template to bind tags',
    );
    expect(
      RegExp(r'<w:sdtPr><w:sdtPr>').firstMatch(documentXml),
      isNull,
      reason: 'no duplicate sdtPr',
    );
  });
}
