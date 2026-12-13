import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/utils/formatters.dart';

/// Satu sheet hasil parse XLSX: nama + baris sel.
class _PreviewSheet {
  _PreviewSheet(this.name, this.rows);
  final String name;
  final List<List<String>> rows;
}

/// Layar pratinjau workbook Excel (.xlsx) Laporan Bengkel Owner.
///
/// Membaca isi asli [xlsxBytes] (workbook.xml + tiap sheet + sharedStrings)
/// lalu menampilkan nama sheet, header, dan isi tabel.
class WorkshopExcelPreviewScreen extends StatelessWidget {
  final Uint8List xlsxBytes;
  final UserModel owner;
  final DateTime? startDate;
  final DateTime? endDate;

  const WorkshopExcelPreviewScreen({
    super.key,
    required this.xlsxBytes,
    required this.owner,
    this.startDate,
    this.endDate,
  });

  List<_PreviewSheet> _parseSheets(Uint8List bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);

    // sharedStrings -> daftar teks.
    final sharedStrings = <String>[];
    final ssFile = archive.findFile('xl/sharedStrings.xml');
    if (ssFile != null) {
      final ssXml = utf8.decode(ssFile.content as List<int>);
      for (final m in RegExp(
        r'<si>(.*?)</si>',
        dotAll: true,
      ).allMatches(ssXml)) {
        final t = RegExp(
          r'<t[^>]*>([^<]*)</t>',
          dotAll: true,
        ).firstMatch(m.group(1) ?? '');
        sharedStrings.add(t?.group(1) ?? '');
      }
    }

    // workbook.xml -> nama sheet + r:id.
    final wbFile = archive.findFile('xl/workbook.xml');
    final relsFile = archive.findFile('xl/_rels/workbook.xml.rels');
    final relIdToTarget = <String, String>{};
    if (relsFile != null) {
      final relsXml = utf8.decode(relsFile.content as List<int>);
      for (final m in RegExp(
        r'<Relationship[^>]*Id="([^"]+)"[^>]*Target="([^"]+)"',
      ).allMatches(relsXml)) {
        relIdToTarget[m.group(1)!] = m.group(2)!;
      }
    }

    final sheets = <_PreviewSheet>[];
    if (wbFile == null) return sheets;
    final wbXml = utf8.decode(wbFile.content as List<int>);
    for (final m in RegExp(
      r'<sheet[^>]*name="([^"]+)"[^>]*r:id="([^"]+)"',
    ).allMatches(wbXml)) {
      final name = m.group(1)!;
      final rid = m.group(2)!;
      final target = relIdToTarget[rid];
      if (target == null) continue;
      final path = target.startsWith('xl/') ? target : 'xl/$target';
      final sheetFile = archive.findFile(path);
      if (sheetFile == null) continue;

      final sheetXml = utf8.decode(sheetFile.content as List<int>);
      final rows = <List<String>>[];
      // Baris: <row r="1">...</row>
      for (final rm in RegExp(
        r'<row\b[^>]*>.*?</row>',
        dotAll: true,
      ).allMatches(sheetXml)) {
        final rowXml = rm.group(0)!;
        final cells = <String>[];
        for (final cm in RegExp(
          r'<c\b[^>]*>.*?</c>',
          dotAll: true,
        ).allMatches(rowXml)) {
          final cell = cm.group(0)!;
          final attrs =
              RegExp(r'<c\b([^>]*)>').firstMatch(cell)?.group(1) ?? '';
          String value = '';
          if (attrs.contains('t="s"')) {
            final v = RegExp(r'<v>(\d+)</v>').firstMatch(cell);
            if (v != null) {
              final idx = int.parse(v.group(1)!);
              if (idx < sharedStrings.length) {
                value = sharedStrings[idx];
              }
            }
          } else if (attrs.contains('t="inlineStr"') ||
              attrs.contains('t="str"')) {
            final t = RegExp(
              r'<t[^>]*>([^<]*)</t>',
              dotAll: true,
            ).firstMatch(cell);
            value = t?.group(1) ?? '';
          } else {
            final v = RegExp(r'<v>([^<]*)</v>').firstMatch(cell);
            value = v?.group(1) ?? '';
          }
          cells.add(value);
        }
        if (cells.any((c) => c.isNotEmpty)) rows.add(cells);
      }
      sheets.add(_PreviewSheet(name, rows));
    }
    return sheets;
  }

  @override
  Widget build(BuildContext context) {
    final hasPeriod = startDate != null || endDate != null;
    final sheets = _parseSheets(xlsxBytes);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pratinjau Excel'),
        backgroundColor: const Color(0xFF1E3A8A),
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Laporan Analisis Bengkel (Excel)',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1E3A8A),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text('Pemilik: ${owner.fullName}'),
                  if (hasPeriod)
                    Text(
                      'Periode: ${startDate != null ? Formatters.formatDate(startDate!.toIso8601String()) : 'Awal'} s/d ${endDate != null ? Formatters.formatDate(endDate!.toIso8601String()) : 'Sekarang'}',
                    ),
                  const SizedBox(height: 12),
                  Text(
                    '${sheets.length} sheet ditemukan: '
                    '${sheets.map((s) => s.name).join(', ')}',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: sheets.isEmpty
                  ? const Center(
                      child: Text('Tidak ada sheet yang dapat ditampilkan.'),
                    )
                  : ListView(
                      children: [
                        for (final sheet in sheets)
                          Card(
                            margin: const EdgeInsets.all(12),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Sheet: ${sheet.name}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF1E3A8A),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  if (sheet.rows.isEmpty)
                                    const Text('(kosong)')
                                  else
                                    Table(
                                      border: TableBorder.all(
                                        color: Colors.grey.shade300,
                                      ),
                                      columnWidths: const {
                                        0: FixedColumnWidth(40),
                                        1: FlexColumnWidth(),
                                      },
                                      children: [
                                        for (
                                          var r = 0;
                                          r < sheet.rows.length;
                                          r++
                                        )
                                          TableRow(
                                            decoration: r == 0
                                                ? BoxDecoration(
                                                    color: Colors.grey.shade200,
                                                  )
                                                : null,
                                            children: [
                                              for (final cell in sheet.rows[r])
                                                Padding(
                                                  padding: const EdgeInsets.all(
                                                    6,
                                                  ),
                                                  child: Text(
                                                    cell,
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      fontWeight: r == 0
                                                          ? FontWeight.bold
                                                          : FontWeight.normal,
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                      ],
                                    ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
